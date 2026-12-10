# When should the whole world's date change? A population study

Prepared 2026-12-10. All instants are UTC times of day. Code is in `scripts/`, per-instant numbers in `results.json`, charts in `charts/`, full tables in `work/tables.md`.

## The question

Earth Metric Time has one clock and one date for the planet, so the date and weekday tick over at the same physical instant for everyone. Today that instant is midnight UTC. This study asks which instant would be best, judged by where people actually live and where the sun is for them, and what it costs to stay at midnight UTC.

## Short answer

1. **Midnight UTC is already close to the best available instant.** The good window is short and lopsided: roughly 22:00 to 00:00 UTC. Midnight UTC is its last good minute. One hour later (01:00 UTC) China's working day has started and the share of humanity at work when the date flips jumps from 3.5% to 23%.
2. **The best single instant depends on what you count:**
   - fewest people awake: **22:00 UTC** (19% awake, against 42% at midnight UTC);
   - fewest people at work, and the shallowest cut into anyone's waking day: **23:00 UTC** (1.7% at work, against 3.5% at midnight UTC);
   - closest to people's own midnight, or fewest people in daylight: **19:00 to 20:00 UTC**;
   - closest to people's own sunrise: **01:10 UTC**, with midnight UTC nearly as good;
   - closest to people's own sunset: **13:20 UTC**.
3. **The criterion I would defend is "how deep into a person's waking day does the change cut"** (defined below). On it the best instant is 23:00 UTC and midnight UTC is 6 minutes per person worse (0.75 h against 0.64 h, on a scale where the worst instant scores 5.1 h). That is the price of staying, and it is small.
4. **"Midnight on the antimeridian" (12:00 UTC), the logic behind today's date line, is close to the worst possible choice for a single worldwide instant.** 96% of people are awake and 36% are at work. The date line works today because each place changes date at its own midnight; take away time zones and that instant lands in the middle of nearly everyone's day.
5. **The case for midnight UTC strengthens over the century.** As population shifts toward Africa (asleep at 00:00 UTC), the share awake at midnight UTC falls from 42% now to 35% in 2050 and 26% in 2100, and by 2100 midnight UTC is itself the optimum on the criterion I defend.

**Recommendation: keep midnight UTC.** If the owner wanted to buy the remaining improvement, the move is one hour earlier, to 23:00 UTC, never later. I do not think one hour is worth giving up alignment with UTC.

**Decision (owner, 2026-12-10): keep midnight UTC.**

## What the date change looks like at midnight UTC

It is three historical day-start conventions at once, one per region:

| Region | Share of world | Local time at 00:00 UTC | Which tradition it resembles |
|---|---|---|---|
| Europe and Africa | 28% | midnight to 3 am | the midnight day |
| South and East Asia | 59% | 5 am (Pakistan), 5:30 (India), 7 am (Jakarta, Bangkok), 8 am (China), 9 am (Japan, Korea) | the sunrise day |
| The Americas | 13% | 4 pm (Los Angeles, winter) to 9 pm (São Paulo) | the sunset day |

Almost nobody has the change at mid-day. The people who feel it are the Americas, where it always falls in the late afternoon or evening, and East Asia, where it falls just as the day starts. Chicago sees it at 6 pm in winter and 7 pm in summer.

![shares](charts/01_shares_by_instant.png)

## Method

**Population.** GHS-POP R2023A from the EU Joint Research Centre's Global Human Settlement Layer, epoch 2025, 30 arc-second (about 1 km) WGS84 grid, downloaded without an account. Summed into 0.25-degree cells (0.25 degrees of longitude is one minute of solar time), leaving 173,251 populated cells. Each cell is represented by its population-weighted centre, not its geometric centre, so coastal cells stay on land.

**Sun.** Declination and the equation of time from the NOAA/Spencer series, for every day of 2026. Sunrise and sunset use the standard definition (sun's centre 0.833 degrees below the horizon, allowing for refraction and the sun's radius). Where the sun does not rise or does not set that day, the cell is counted as fully dark or fully lit for the daylight share and left out of the sunrise/sunset gap statistics; this affects 0.005% of person-days.

**Legal clocks.** Each cell is assigned its tz-database zone (395 zones occur) using the `timezonefinder` package, and its UTC offset is looked up for every day of 2026, so summer time, China's single zone, India's half hour and Spain's offset from the sun are all respected.

**Candidate instants.** Every minute of the UTC day was scored; `results.json` holds every tenth minute (144 instants) and optima are quoted to 10 minutes.

**Criteria.**

| Criterion | Definition |
|---|---|
| Sun up | Share of people with the sun above the horizon at the instant. Annual mean over 365 days, plus the two solstices and two equinoxes. |
| Awake | Share whose local time is between 07:00 and 23:00, computed by local solar time and by legal clock time. Variants: 06:00-22:00, 08:00-24:00, and a smooth model in which wake-up times are spread around 06:45 and bedtimes around 23:15 with about an hour's spread. The smooth model is my assumption, not survey data. |
| Working hours | Share whose local time is between 09:00 and 17:00, by solar time and by legal clock. Every day is treated as a working day and every person as a worker: read it as "people in the business part of their day". |
| Gap to solar midnight, sunrise, sunset | For each person, the time between the instant and their nearest local solar midnight (or sunrise, or sunset), up to 12 hours. Mean, median, 90th percentile, shares within 1, 2 and 3 hours. |
| Depth of cut (added by me) | For each person: zero if asleep at the instant; otherwise the hours to the nearer end of their waking day. A change ten minutes after waking scores 0.17; a change at 3 pm scores 8. Averaged over everyone. |

**Future population.** Each cell's 2025 population is multiplied by its country's growth to 2050 and 2100 in the UN World Population Prospects 2024 medium variant. Countries come from Natural Earth 1:10m boundaries.

### Checks

| Check | Reference | This study | Difference |
|---|---|---|---|
| Greenwich sunrise / sunset, 21 Jun 2026 | 03:43 / 20:21 UTC (US Naval Observatory) | 03:42 / 20:20 | 1 minute |
| Chicago sunrise / sunset, 21 Dec 2026 | 07:15 / 16:23 CST (USNO) | 07:14 / 16:22 | 1 minute |
| Nairobi sunrise / sunset, 20 Mar 2026 | 06:37 / 18:43 EAT (USNO) | 06:38 / 18:44 | 1 minute |
| Tromsø (69.65 N) on 21 Dec and 21 Jun | polar night; midnight sun | 0 h and 24 h of daylight | correct |
| World population, 2025 | 8.232 billion (UN WPP 2024) | 8.192 billion (grid total) | -0.5% |
| World population scaled to 2050 / 2100 | 9.664 / 10.180 billion (UN) | 9.603 / 10.086 billion | -0.6% / -0.9% |

## Results

### The optimum under each criterion

Lower is better except where marked. "Near-best window" is the unbroken run of instants within one percentage point (or 0.1 h) of the best.

| Criterion | Best instant | Value at best | Near-best window | At 00:00 UTC | At 12:00 UTC | Worst instant, value |
|---|---|---|---|---|---|---|
| Sun up, annual mean | 19:50 | 14.0% | 19:10-21:00 | 38.6% | 63.3% | 07:40, 86.4% |
| Sun up, 20 March | 19:20 | 13.0% | 18:50-21:30 | 34.5% | 66.6% | 09:20, 87.2% |
| Sun up, 21 June | 20:40 | 16.1% | 20:20-20:40 | 51.6% | 72.0% | 09:50, 89.5% |
| Sun up, 23 September | 19:30 | 13.0% | 18:30-21:20 | 37.4% | 64.8% | 09:10, 87.2% |
| Sun up, 21 December | 21:40 | 11.6% | 21:20-22:10 | 30.1% | 50.3% | 08:40, 85.0% |
| Awake 07-23, solar time | 22:40 | 23.6% | 22:30-22:50 | 37.8% | 92.6% | 13:40, 97.1% |
| Awake 07-23, legal clock | 22:00 | 19.0% | 22:00-22:50 | 41.6% | 96.0% | 13:00, 98.3% |
| Awake, smooth model, legal clock | 21:50 | 30.4% | 21:30-22:20 | 41.6% | 95.0% | 13:00, 96.4% |
| Working hours, solar time | 23:40 | 2.9% | 23:10-00:20 | 3.1% | 40.6% | 08:40, 76.4% |
| Working hours, legal clock | 23:00 | 1.7% | 23:00-23:50 | 3.5% | 35.9% | 08:10, 81.0% |
| Depth of cut, waking day 07-23, legal clock | 23:00 | 0.64 h | 22:10-23:50 | 0.75 h | 4.63 h | 09:30, 5.08 h |
| Depth of cut, smooth model, legal clock | 23:00 | 0.84 h | 22:00-00:10 | 0.91 h | 4.83 h | 09:40, 5.20 h |
| Mean gap to solar midnight | 19:00 | 3.32 h | 18:20-20:10 | 4.79 h | 7.21 h | 07:00, 8.68 h |
| Mean gap to sunrise | 01:10 | 3.37 h | 00:10-02:20 | 3.50 h | 8.50 h | 13:10, 8.64 h |
| Mean gap to sunset | 13:20 | 3.37 h | 12:20-14:30 | 8.46 h | 3.54 h | 01:20, 8.63 h |
| Within 2 h of solar midnight (higher is better) | 17:30 | 50.9% | 17:20-17:40 | 18.8% | 0.3% | 10:30, 0.1% |
| Within 2 h of sunrise (higher is better) | 23:20 | 46.3% | 23:10-23:40 | 44.2% | 9.0% | 17:00, 0.3% |

In plain terms:

- **Daylight.** At the best instant (19:50 UTC) one person in seven has the sun up. At midnight UTC it is nearly four in ten, swinging from three in ten in December to five in ten in June, because most people live in the northern hemisphere and midnight UTC is early morning for Asia.
- **Awake.** At 22:00 UTC about one person in five is awake: essentially the Americas, in their afternoon. At midnight UTC it is about two in five, because 1.4 billion people in China, on one legal clock, got up an hour earlier. At 12:00 UTC it is nearly everyone.
- **At work.** At midnight UTC about one person in thirty is in working hours: Japan and Korea in the first minutes of their working day, eastern Australia, and the west coast of North America in winter. The best instant, 23:00 UTC, halves that. Neither number is large.
- **Midnight.** The instant closest to everybody's own midnight is 19:00 UTC, when it is solar midnight in Pakistan and western India. Even there the typical person is 2.7 hours from their own midnight, because people are spread around most of the globe. No single instant can be "midnight" for the world; the best one is within two hours of midnight for a third of it.
- **Sunrise.** Midnight UTC is, almost exactly, the world's dawn: 44% of people are within two hours of their own sunrise, against a best possible 46%.

![gaps](charts/02_gap_to_solar_events.png)

### How sharp is each optimum?

The awake and working-hours curves are staircases, because two time zones hold a third of humanity (China 17%, India 18%). That makes the hard-edged versions touchy: moving the assumed wake-up time by an hour moves the "fewest awake" optimum by an hour (21:00, 22:00 or 23:00 UTC for waking days starting at 6, 7 or 8). The smooth model removes the steps and gives a shallow bowl: 30% awake at the best instant, 34% at 23:00 UTC, 42% at midnight UTC.

The floor is asymmetric. Moving earlier than 22:00 UTC costs little at first. Moving later than 00:00 UTC is a cliff:

| Instant (UTC) | 21:00 | 22:00 | 23:00 | 00:00 | 01:00 | 02:00 | 03:00 |
|---|---|---|---|---|---|---|---|
| Awake (07-23, legal clock) | 25% | 19% | 36% | 42% | 45% | 64% | 62% |
| Awake (smooth model) | 33% | 30% | 34% | 42% | 51% | 60% | 66% |
| In working hours | 6.9% | 4.0% | 1.7% | 3.5% | 23% | 29% | 32% |
| Depth of cut (hours) | 0.98 | 0.76 | 0.64 | 0.75 | 0.91 | 1.19 | 1.65 |

![depth](charts/03_split_depth.png)

### The price of staying at midnight UTC

| Measure | Best instant | Value at best | At midnight UTC | Price of staying |
|---|---|---|---|---|
| Depth of cut into the waking day | 23:00 | 0.64 h | 0.75 h | 6 minutes per person; about 2% of the range between best and worst |
| People in working hours | 23:00 | 1.7% | 3.5% | about 150 million more people, mostly Japan and Korea at 9:00 sharp |
| People awake, hard-edged model | 22:00 | 19% | 42% | about 1.9 billion more people awake, nearly all within an hour or two of getting up |
| People awake, smooth model | 21:50 | 30% | 42% | about 900 million more |
| People in daylight | 19:50 | 14% | 39% | about 2 billion more |
| Mean distance from own midnight | 19:00 | 3.3 h | 4.8 h | 1.5 hours further |
| Mean distance from own sunrise | 01:10 | 3.4 h | 3.5 h | 8 minutes |

The large numbers in the middle rows are real but need reading carefully. The extra 1.9 billion awake at midnight UTC are almost all in East and South-East Asia at 7 to 9 in the morning. For them the date changes around breakfast, which is how a sunrise-based day has always worked. The depth-of-cut measure exists to tell that case apart from a change at 3 pm.

### 12:00 UTC, midnight on the antimeridian

96% awake, 36% in working hours, depth of cut 4.6 hours against a worst possible 5.1. It is 5:30 pm in India, 8 pm in China, lunchtime in Europe and Africa, and 6 to 9 am in the Americas. The only criterion it serves is the sunset day: it is 10 minutes off the best instant's score for "closest to everyone's sunset" (3.54 h against 3.37 h at 13:20 UTC), so it is defensible only for a deliberately sunset-anchored day.

### Which criterion I would defend, and why

**Depth of cut into the waking day, with "people in working hours" as a check.**

- The harm of a mid-day date change is that one lived day carries two dates and two weekday names: "see you Tuesday" becomes ambiguous, and a shift, a school day or a market session straddles two dates. That harm is nil for a sleeper, small for someone who has just got up or is about to go to bed, and greatest in the middle of the day. A plain "share awake" count treats a change at 7:10 am as badly as one at 3 pm, and so over-penalises midnight UTC for China's early start.
- It does not presuppose midnight. Sunset, sunrise and midnight conventions all put the boundary at or beyond the edge of the active day; the noon-based day is the only one that cut the middle. A measure that rewards any edge-of-day placement is neutral between the surviving traditions, and midnight UTC turns out to give each large region one of them.
- It is much less touchy than the awake count: across the 06-22, 07-23 and 08-24 waking days and the smooth model the optimum stays between 22:00 and 00:00 UTC and midnight UTC is never more than 0.27 h from the best.
- "Daylight" and "distance from solar midnight" I would not defend. They point at 19:00 to 20:00 UTC, which is evening for Europe and Africa (at 19:00, 93% and 100% awake) and puts 13% of people in working hours. They measure where the sun is, not what people are doing.

### Solar time against legal clocks

Using legal clocks instead of the sun moves the awake optimum 40 minutes earlier (22:40 to 22:00 UTC) and deepens it (24% to 19%), because most people's clocks run ahead of the sun: western China, western Europe, and anywhere on summer time. The conclusions do not change.

![solar vs clock](charts/05_solar_vs_legal_clock.png)

Seasonal daylight curves: ![seasons](charts/04_sun_up_by_season.png)

### Future population

| Measure | Population | Best instant | Value at best | At 00:00 UTC | At 23:00 UTC | At 12:00 UTC |
|---|---|---|---|---|---|---|
| Awake 07-23, legal clock | 2025 | 22:00 | 19.0% | 41.6% | 36.3% | 96.0% |
| | 2050 | 22:00 | 18.3% | 35.4% | 30.6% | 96.1% |
| | 2100 | 22:00 | 17.9% | 25.5% | 21.4% | 96.3% |
| Awake, smooth model | 2025 | 21:50 | 30.4% | 41.6% | 34.2% | 95.0% |
| | 2050 | 22:20 | 29.9% | 36.4% | 31.1% | 95.2% |
| | 2100 | 23:20 | 26.4% | 27.8% | 26.6% | 95.5% |
| Working hours | 2025 | 23:00 | 1.7% | 3.5% | 1.7% | 35.9% |
| | 2100 | 23:00 | 1.8% | 2.3% | 1.8% | 52.0% |
| Depth of cut | 2025 | 23:00 | 0.64 h | 0.75 h | 0.64 h | 4.63 h |
| | 2050 | 23:00 | 0.60 h | 0.67 h | 0.60 h | 4.88 h |
| | 2100 | 00:00 | 0.55 h | 0.55 h | 0.55 h | 5.31 h |
| Mean gap to solar midnight | 2025 | 19:00 | 3.32 h | 4.79 h | 4.21 h | 7.21 h |
| | 2100 | 21:30 | 2.88 h | 3.87 h | 3.31 h | 8.13 h |

Africa goes from 1.5 billion to 3.8 billion by 2100 while Asia peaks and falls back to 4.6 billion. The world's population centre moves from 66 E to 47 E, about 1.3 hours of solar time westward, and every optimum drifts later, toward midnight UTC. By 2100 the price of staying is close to nil on every waking-day measure. 12:00 UTC gets worse.

![future](charts/06_future_population.png)

### Where the change falls

![longitude](charts/07_longitude_vs_night.png)

![map](charts/08_world_map_day_night.png)

The full tables for the 40 largest urban areas and the continental centres are in the appendix (T5, T6). A selection, legal clock time, winter / summer where they differ:

| City | 22:00 UTC | 23:00 UTC | 00:00 UTC (today) | 12:00 UTC |
|---|---|---|---|---|
| Tokyo, Seoul | 07:00 | 08:00 | 09:00 | 21:00 |
| Shanghai, Beijing, Manila | 06:00 | 07:00 | 08:00 | 20:00 |
| Jakarta, Bangkok | 05:00 | 06:00 | 07:00 | 19:00 |
| Delhi, Mumbai | 03:30 | 04:30 | 05:30 | 17:30 |
| Karachi | 03:00 | 04:00 | 05:00 | 17:00 |
| Moscow, Istanbul | 01:00 | 02:00 | 03:00 | 15:00 |
| Cairo | 00:00 / 01:00 | 01:00 / 02:00 | 02:00 / 03:00 | 14:00 / 15:00 |
| Lagos, Kinshasa | 23:00 | 00:00 | 01:00 | 13:00 |
| Paris | 23:00 / 00:00 | 00:00 / 01:00 | 01:00 / 02:00 | 13:00 / 14:00 |
| London | 22:00 / 23:00 | 23:00 / 00:00 | 00:00 / 01:00 | 12:00 / 13:00 |
| São Paulo, Buenos Aires | 19:00 | 20:00 | 21:00 | 09:00 |
| New York | 17:00 / 18:00 | 18:00 / 19:00 | 19:00 / 20:00 | 07:00 / 08:00 |
| Chicago | 16:00 / 17:00 | 17:00 / 18:00 | 18:00 / 19:00 | 06:00 / 07:00 |
| Mexico City | 16:00 | 17:00 | 18:00 | 06:00 |
| Los Angeles | 14:00 / 15:00 | 15:00 / 16:00 | 16:00 / 17:00 | 04:00 / 05:00 |

Moving the instant earlier helps Asia and hurts the Americas, hour for hour: at 23:00 UTC the change reaches Los Angeles at 3 pm in winter. The Americas are 13% of the world and are entirely awake at every instant from 19:00 to 00:00 UTC, so no instant in the good window spares them.

## Caveats and things I do not trust

- **The awake and working-hours models are crude.** Everyone is assumed to keep the same hours on the same clock, every day is a weekday, and nobody works shifts. Real sleep timing differs by country by an hour or more, and I did not find or use a worldwide dataset to replace the assumption. Read the hard-edged awake optimum as "22:00 UTC give or take an hour". The smooth model's spread is my assumption.
- **The step at 23:00 UTC is China.** Whether 23:00 UTC scores 19% or 36% awake depends entirely on whether China is assumed to wake before or after 07:00 Beijing time. Any conclusion resting on that step is fragile; the depth-of-cut measure does not rest on it.
- **Population grid.** GHS-POP 2025 is a 2023 projection built from census data spread onto detected built-up area. It can under-count scattered rural population, and the underlying censuses in several large countries are old. Its total is 0.5% under the UN figure. None of this can move a longitude-driven result by much: the findings depend on billions of people being in the right time zone, not the right square kilometre.
- **Future populations** scale whole countries uniformly, so internal shifts are ignored, and 2100 projections are uncertain by billions. Time zone rules are held at 2026.
- **0.25-degree cells** take one time zone and one country each; border cells are assigned whole. 3% of cells (1% of population) had a centre just offshore and were given the nearest country.
- **Daylight** uses the geometric horizon; terrain, twilight and weather are ignored.
- **City ranking** uses Natural Earth's agglomeration estimates, which are older than the grid and under-state fast-growing cities (Delhi, Dhaka, Lagos, Kinshasa). Only the ranking uses them.
- **Not attempted:** weighting people by economic activity, travel or communication volume (which would pull the optimum toward sparing North America, Europe and East Asia); any measure of the one-off cost of moving away from UTC midnight; twilight-based criteria.

## Data sources

| Dataset | Used for | Source | Location |
|---|---|---|---|
| GHS-POP R2023A, epoch 2025, 30 arc-second, WGS84 (European Commission JRC) | population by location | jeodpp.jrc.ec.europa.eu open data | `data/ghsl/` |
| World Population Prospects 2024, total population, medium variant (UN DESA) | 2025 check, 2050 and 2100 scaling | population.un.org | `data/wpp/` |
| Natural Earth 1:10m admin-0 countries and populated places | country and continent of each cell; city list | naciscdn.org | `data/naturalearth/` |
| tz database (system zoneinfo) and `timezonefinder` zone boundaries | legal clock time | Python packages in `venv/` | |
| US Naval Observatory one-day sun data | almanac check | aa.usno.navy.mil | values in `scripts/verify.py` |

## Rerunning

```
cd research/day-start
venv/bin/python3 -I scripts/prep_grid.py       # raster -> work/cells.npz (30 s)
venv/bin/python3 -I scripts/compute.py         # -> results.json, work/curves.npz (25 s)
venv/bin/python3 -I scripts/verify.py          # almanac and population checks
venv/bin/python3 -I scripts/tables_charts.py   # -> charts/*.png, work/tables.md
```

`results.json` holds, for each of the three populations (2025, 2050, 2100), every criterion at 144 instants (`curves`), the optimum and plateau of each (`summary`), and the population centres.

# Appendix: full tables

### T1. Optimum under each criterion (2025 population)

| Criterion | Good direction | Best instant (UTC) | Value at best | Within tolerance from-to (UTC) | At 00:00 UTC | At 12:00 UTC | Worst instant (UTC) | Value at worst |
|---|---|---|---|---|---|---|---|---|
| Sun above horizon, annual mean | lower | 19:50 | 14.0% | 19:10-21:00 (1.8 h wide, 1 point) | 38.6% | 63.3% | 07:40 | 86.4% |
| Sun above horizon, 20 Mar | lower | 19:20 | 13.0% | 18:50-21:30 (2.7 h wide, 1 point) | 34.5% | 66.6% | 09:20 | 87.2% |
| Sun above horizon, 21 Jun | lower | 20:40 | 16.1% | 20:20-20:40 (0.3 h wide, 1 point) | 51.6% | 72.0% | 09:50 | 89.5% |
| Sun above horizon, 23 Sep | lower | 19:30 | 13.0% | 18:30-21:20 (2.8 h wide, 1 point) | 37.4% | 64.8% | 09:10 | 87.2% |
| Sun above horizon, 21 Dec | lower | 21:40 | 11.6% | 21:20-22:10 (0.8 h wide, 1 point) | 30.1% | 50.3% | 08:40 | 85.0% |
| Awake 07-23, solar time | lower | 22:40 | 23.6% | 22:30-22:50 (0.3 h wide, 1 point) | 37.8% | 92.6% | 13:40 | 97.1% |
| Awake 07-23, legal clock | lower | 22:00 | 19.0% | 22:00-22:50 (0.8 h wide, 1 point) | 41.6% | 96.0% | 13:00 | 98.3% |
| Awake 06-22, legal clock | lower | 21:00 | 19.0% | 21:00-21:50 (0.8 h wide, 1 point) | 44.8% | 98.3% | 12:00 | 98.3% |
| Awake 08-24, legal clock | lower | 23:00 | 19.0% | 23:00-23:50 (0.8 h wide, 1 point) | 36.3% | 93.1% | 14:00 | 98.3% |
| Awake, smooth model, legal clock | lower | 21:50 | 30.4% | 21:30-22:20 (0.8 h wide, 1 point) | 41.6% | 95.0% | 13:00 | 96.4% |
| Working hours 09-17, solar time | lower | 23:40 | 2.9% | 23:10-00:20 (1.2 h wide, 1 point) | 3.1% | 40.6% | 08:40 | 76.4% |
| Working hours 09-17, legal clock | lower | 23:00 | 1.7% | 23:00-23:50 (0.8 h wide, 1 point) | 3.5% | 35.9% | 08:10 | 81.0% |
| Depth of cut into waking day 07-23, legal clock | lower | 23:00 | 0.64 h | 22:10-23:50 (1.7 h wide, 0.1 h) | 0.75 h | 4.63 h | 09:30 | 5.08 h |
| Depth of cut, smooth model, legal clock | lower | 23:00 | 0.84 h | 22:00-00:10 (2.2 h wide, 0.1 h) | 0.91 h | 4.83 h | 09:40 | 5.20 h |
| Depth of cut, waking day 06-22 | lower | 22:00 | 0.64 h | 21:10-22:50 (1.7 h wide, 0.1 h) | 0.91 h | 4.25 h | 08:30 | 5.08 h |
| Depth of cut, waking day 08-24 | lower | 00:00 | 0.64 h | 23:10-00:50 (1.7 h wide, 0.1 h) | 0.64 h | 4.82 h | 10:30 | 5.08 h |
| Mean gap to local solar midnight | lower | 19:00 | 3.32 h | 18:20-20:10 (1.8 h wide, 0.1 h) | 4.79 h | 7.21 h | 07:00 | 8.68 h |
| Mean gap to legal-clock midnight | lower | 18:30 | 3.18 h | 18:20-19:50 (1.5 h wide, 0.1 h) | 4.96 h | 7.04 h | 06:30 | 8.82 h |
| Mean gap to local sunrise | lower | 01:10 | 3.37 h | 00:10-02:20 (2.2 h wide, 0.1 h) | 3.50 h | 8.50 h | 13:10 | 8.63 h |
| Mean gap to local sunset | lower | 13:20 | 3.37 h | 12:20-14:30 (2.2 h wide, 0.1 h) | 8.46 h | 3.54 h | 01:20 | 8.63 h |
| Within 2 h of solar midnight | higher | 17:30 | 50.9% | 17:20-17:40 (0.3 h wide, 1 point) | 18.8% | 0.3% | 10:30 | 0.1% |
| Within 2 h of sunrise | higher | 23:20 | 46.3% | 23:10-23:40 (0.5 h wide, 1 point) | 44.2% | 9.0% | 17:00 | 0.3% |
| Within 2 h of sunset | higher | 11:40 | 45.9% | 11:20-12:00 (0.7 h wide, 1 point) | 9.1% | 45.1% | 05:10 | 0.3% |

### T2. Every criterion at the candidate instants (2025 population)

| Measure | 19:00 UTC | 22:00 UTC | 23:00 UTC | 00:00 UTC | 12:00 UTC |
|---|---|---|---|---|---|
| Sun above horizon, annual mean | 15.0% | 20.8% | 30.1% | 38.6% | 63.3% |
| Sun above horizon, 20 Mar | 13.5% | 17.0% | 32.0% | 34.5% | 66.6% |
| Sun above horizon, 21 Jun | 19.7% | 30.4% | 36.8% | 51.6% | 72.0% |
| Sun above horizon, 23 Sep | 13.2% | 21.5% | 33.8% | 37.4% | 64.8% |
| Sun above horizon, 21 Dec | 13.3% | 12.2% | 17.0% | 30.1% | 50.3% |
| Awake 07-23, solar time | 45.1% | 27.1% | 25.1% | 37.8% | 92.6% |
| Awake 07-23, legal clock | 44.5% | 19.0% | 36.3% | 41.6% | 96.0% |
| Awake 06-22, legal clock | 33.2% | 36.3% | 41.6% | 44.8% | 98.3% |
| Awake 08-24, legal clock | 45.5% | 25.2% | 19.0% | 36.3% | 93.1% |
| Awake, smooth model, legal clock | 47.0% | 30.4% | 34.2% | 41.6% | 95.0% |
| Working hours 09-17, solar time | 12.9% | 7.4% | 4.0% | 3.1% | 40.6% |
| Working hours 09-17, legal clock | 12.9% | 4.0% | 1.7% | 3.5% | 35.9% |
| Depth of cut into waking day 07-23, legal clock | 1.54 h | 0.76 h | 0.64 h | 0.75 h | 4.63 h |
| Depth of cut, smooth model, legal clock | 1.68 h | 0.92 h | 0.84 h | 0.91 h | 4.83 h |
| Depth of cut, waking day 06-22 | 1.23 h | 0.64 h | 0.75 h | 0.91 h | 4.25 h |
| Depth of cut, waking day 08-24 | 1.80 h | 0.98 h | 0.76 h | 0.64 h | 4.82 h |
| Mean gap to local solar midnight | 3.32 h | 3.77 h | 4.21 h | 4.79 h | 7.21 h |
| Mean gap to legal-clock midnight | 3.20 h | 3.77 h | 4.27 h | 4.96 h | 7.04 h |
| Mean gap to local sunrise | 6.43 h | 4.33 h | 3.82 h | 3.50 h | 8.50 h |
| Mean gap to local sunset | 5.46 h | 7.57 h | 8.11 h | 8.46 h | 3.54 h |
| Within 2 h of solar midnight | 33.6% | 28.3% | 28.9% | 18.8% | 0.3% |
| Within 2 h of sunrise | 3.1% | 33.5% | 44.8% | 44.2% | 9.0% |
| Within 2 h of sunset | 13.9% | 8.9% | 9.8% | 9.1% | 45.1% |

### T3. Distribution of the gap between the change and each person's solar events (annual, 2025 population)

| Event | Instant (UTC) | Mean gap | Median gap | 90th percentile | Within 1 h | Within 2 h | Within 3 h |
|---|---|---|---|---|---|---|---|
| Solar midnight | 19:00 | 3.32 h | 2.67 h | 8.92 h | 23.7% | 33.6% | 60.4% |
| Solar midnight | 22:00 | 3.77 h | 3.55 h | 6.85 h | 16.7% | 28.3% | 39.4% |
| Solar midnight | 23:00 | 4.21 h | 4.40 h | 7.12 h | 15.0% | 28.9% | 32.2% |
| Solar midnight | 00:00 | 4.79 h | 5.18 h | 7.92 h | 12.3% | 18.8% | 30.4% |
| Solar midnight | 12:00 | 7.21 h | 6.82 h | 11.25 h | 0.1% | 0.3% | 1.8% |
| Sunrise | 19:00 | 6.43 h | 6.07 h | 10.33 h | 0.8% | 3.1% | 11.2% |
| Sunrise | 22:00 | 4.33 h | 3.22 h | 9.75 h | 19.7% | 33.5% | 47.7% |
| Sunrise | 23:00 | 3.82 h | 2.43 h | 9.97 h | 23.3% | 44.8% | 54.3% |
| Sunrise | 00:00 | 3.50 h | 2.43 h | 9.55 h | 25.3% | 44.2% | 56.5% |
| Sunrise | 12:00 | 8.50 h | 9.57 h | 11.55 h | 5.3% | 9.0% | 11.2% |
| Sunset | 19:00 | 5.46 h | 5.82 h | 8.93 h | 5.5% | 13.9% | 22.6% |
| Sunset | 22:00 | 7.57 h | 8.60 h | 11.45 h | 4.3% | 8.9% | 13.1% |
| Sunset | 23:00 | 8.11 h | 9.45 h | 11.63 h | 5.4% | 9.8% | 12.6% |
| Sunset | 00:00 | 8.46 h | 9.60 h | 11.53 h | 5.5% | 9.1% | 11.3% |
| Sunset | 12:00 | 3.54 h | 2.40 h | 9.60 h | 25.0% | 45.1% | 56.0% |

### T4. Share of each continent awake (07:00-23:00 legal clock) at the candidate instants

| Continent | Population 2025 (millions) | 19:00 UTC | 22:00 UTC | 23:00 UTC | 00:00 UTC | 12:00 UTC |
|---|---|---|---|---|---|---|
| Asia | 4816 | 7.6% | 4.4% | 38.6% | 47.3% | 100.0% |
| Africa | 1527 | 100.0% | 13.0% | 0.0% | 0.0% | 100.0% |
| Europe | 744 | 92.6% | 6.1% | 1.5% | 3.2% | 99.9% |
| North America | 611 | 100.0% | 100.0% | 100.0% | 100.0% | 49.8% |
| South America | 446 | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% |
| Oceania | 47 | 15.4% | 93.9% | 100.0% | 100.0% | 63.0% |

### T5. Local time of the change at each continent's population-weighted centre

Legal clock time (January / July where summer time makes them differ); solar time in brackets.

| Centre of | Lat, lon | Time zone there | 19:00 UTC | 22:00 UTC | 23:00 UTC | 00:00 UTC | 12:00 UTC |
|---|---|---|---|---|---|---|---|
| World | 35.6, 65.7 | Asia/Kabul | 23:30 (23:23) | 02:30 (02:23) | 03:30 (03:23) | 04:30 (04:23) | 16:30 (16:23) |
| Asia | 27.3, 93.6 | Asia/Kolkata | 00:30 (01:14) | 03:30 (04:14) | 04:30 (05:14) | 05:30 (06:14) | 17:30 (18:14) |
| Africa | 5.8, 20.1 | Africa/Bangui | 20:00 (20:20) | 23:00 (23:20) | 00:00 (00:20) | 01:00 (01:20) | 13:00 (13:20) |
| Europe | 51.2, 17.1 | Europe/Warsaw | 20:00 / 21:00 (20:08) | 23:00 / 00:00 (23:08) | 00:00 / 01:00 (00:08) | 01:00 / 02:00 (01:08) | 13:00 / 14:00 (13:08) |
| North America | 32.0, -91.8 | America/Chicago | 13:00 / 14:00 (12:53) | 16:00 / 17:00 (15:53) | 17:00 / 18:00 (16:53) | 18:00 / 19:00 (17:53) | 06:00 / 07:00 (05:53) |
| South America | -14.3, -58.2 | America/Cuiaba | 15:00 (15:07) | 18:00 (18:07) | 19:00 (19:07) | 20:00 (20:07) | 08:00 (08:07) |
| Oceania | -26.7, 150.4 | Australia/Brisbane | 05:00 (05:02) | 08:00 (08:02) | 09:00 (09:02) | 10:00 (10:02) | 22:00 (22:02) |

Centres under projected populations: 2025 world centre 35.6, 65.7; 2050 world centre 31.7, 58.5; 2100 world centre 25.4, 46.5.

### T6. Local legal clock time of the change in the 40 largest urban areas

Ranked by Natural Earth's urban-agglomeration estimate (POP_MAX). One time means no summer time; two means January / July.

| # | Urban area | Country | Population (millions) | 19:00 UTC | 22:00 UTC | 23:00 UTC | 00:00 UTC | 12:00 UTC |
|---|---|---|---|---|---|---|---|---|
| 1 | Tokyo | Japan | 35.7 | 04:00 | 07:00 | 08:00 | 09:00 | 21:00 |
| 2 | New York | United States of America | 19.0 | 14:00 / 15:00 | 17:00 / 18:00 | 18:00 / 19:00 | 19:00 / 20:00 | 07:00 / 08:00 |
| 3 | Mexico City | Mexico | 19.0 | 13:00 | 16:00 | 17:00 | 18:00 | 06:00 |
| 4 | Mumbai | India | 19.0 | 00:30 | 03:30 | 04:30 | 05:30 | 17:30 |
| 5 | São Paulo | Brazil | 18.8 | 16:00 | 19:00 | 20:00 | 21:00 | 09:00 |
| 6 | Delhi | India | 15.9 | 00:30 | 03:30 | 04:30 | 05:30 | 17:30 |
| 7 | Shanghai | China | 15.0 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |
| 8 | Kolkata | India | 14.8 | 00:30 | 03:30 | 04:30 | 05:30 | 17:30 |
| 9 | Dhaka | Bangladesh | 12.8 | 01:00 | 04:00 | 05:00 | 06:00 | 18:00 |
| 10 | Buenos Aires | Argentina | 12.8 | 16:00 | 19:00 | 20:00 | 21:00 | 09:00 |
| 11 | Los Angeles | United States of America | 12.5 | 11:00 / 12:00 | 14:00 / 15:00 | 15:00 / 16:00 | 16:00 / 17:00 | 04:00 / 05:00 |
| 12 | Karachi | Pakistan | 12.1 | 00:00 | 03:00 | 04:00 | 05:00 | 17:00 |
| 13 | Cairo | Egypt | 11.9 | 21:00 / 22:00 | 00:00 / 01:00 | 01:00 / 02:00 | 02:00 / 03:00 | 14:00 / 15:00 |
| 14 | Rio de Janeiro | Brazil | 11.7 | 16:00 | 19:00 | 20:00 | 21:00 | 09:00 |
| 15 | Ōsaka | Japan | 11.3 | 04:00 | 07:00 | 08:00 | 09:00 | 21:00 |
| 16 | Beijing | China | 11.1 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |
| 17 | Manila | Philippines | 11.1 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |
| 18 | Moscow | Russia | 10.5 | 22:00 | 01:00 | 02:00 | 03:00 | 15:00 |
| 19 | Istanbul | Turkey | 10.1 | 22:00 | 01:00 | 02:00 | 03:00 | 15:00 |
| 20 | Paris | France | 9.9 | 20:00 / 21:00 | 23:00 / 00:00 | 00:00 / 01:00 | 01:00 / 02:00 | 13:00 / 14:00 |
| 21 | Seoul | South Korea | 9.8 | 04:00 | 07:00 | 08:00 | 09:00 | 21:00 |
| 22 | Lagos | Nigeria | 9.5 | 20:00 | 23:00 | 00:00 | 01:00 | 13:00 |
| 23 | Jakarta | Indonesia | 9.1 | 02:00 | 05:00 | 06:00 | 07:00 | 19:00 |
| 24 | Chicago | United States of America | 9.0 | 13:00 / 14:00 | 16:00 / 17:00 | 17:00 / 18:00 | 18:00 / 19:00 | 06:00 / 07:00 |
| 25 | Guangzhou | China | 8.8 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |
| 26 | London | United Kingdom | 8.6 | 19:00 / 20:00 | 22:00 / 23:00 | 23:00 / 00:00 | 00:00 / 01:00 | 12:00 / 13:00 |
| 27 | Lima | Peru | 8.0 | 14:00 | 17:00 | 18:00 | 19:00 | 07:00 |
| 28 | Tehran | Iran | 7.9 | 22:30 | 01:30 | 02:30 | 03:30 | 15:30 |
| 29 | Kinshasa | Congo (Kinshasa) | 7.8 | 20:00 | 23:00 | 00:00 | 01:00 | 13:00 |
| 30 | Bogota | Colombia | 7.8 | 14:00 | 17:00 | 18:00 | 19:00 | 07:00 |
| 31 | Shenzhen | China | 7.6 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |
| 32 | Wuhan | China | 7.2 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |
| 33 | Hong Kong | Hong Kong S.A.R. | 7.2 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |
| 34 | Tianjin | China | 7.2 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |
| 35 | Chennai | India | 7.2 | 00:30 | 03:30 | 04:30 | 05:30 | 17:30 |
| 36 | Taipei | Taiwan | 6.9 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |
| 37 | Bengaluru | India | 6.8 | 00:30 | 03:30 | 04:30 | 05:30 | 17:30 |
| 38 | Bangkok | Thailand | 6.7 | 02:00 | 05:00 | 06:00 | 07:00 | 19:00 |
| 39 | Lahore | Pakistan | 6.6 | 00:00 | 03:00 | 04:00 | 05:00 | 17:00 |
| 40 | Chongqing | China | 6.5 | 03:00 | 06:00 | 07:00 | 08:00 | 20:00 |

### T7. Sensitivity to future population (UN WPP 2024 medium variant, country totals)

| Measure | Population | Best instant (UTC) | Value at best | At 00:00 UTC | At 23:00 UTC | At 22:00 UTC | At 12:00 UTC |
|---|---|---|---|---|---|---|---|
| Sun above horizon, annual mean | 2025 | 19:50 | 14.0% | 38.6% | 30.1% | 20.8% | 63.3% |
| Sun above horizon, annual mean | 2050 | 19:50 | 13.0% | 33.1% | 25.6% | 18.1% | 68.8% |
| Sun above horizon, annual mean | 2100 | 19:50 | 11.6% | 23.7% | 18.4% | 14.2% | 78.0% |
| Awake 07-23, legal clock | 2025 | 22:00 | 19.0% | 41.6% | 36.3% | 19.0% | 96.0% |
| Awake 07-23, legal clock | 2050 | 22:00 | 18.3% | 35.4% | 30.6% | 18.3% | 96.1% |
| Awake 07-23, legal clock | 2100 | 22:00 | 17.9% | 25.5% | 21.4% | 17.9% | 96.3% |
| Awake, smooth model, legal clock | 2025 | 21:50 | 30.4% | 41.6% | 34.2% | 30.4% | 95.0% |
| Awake, smooth model, legal clock | 2050 | 22:20 | 29.9% | 36.4% | 31.1% | 30.2% | 95.2% |
| Awake, smooth model, legal clock | 2100 | 23:20 | 26.4% | 27.8% | 26.6% | 30.9% | 95.5% |
| Working hours 09-17, legal clock | 2025 | 23:00 | 1.7% | 3.5% | 1.7% | 4.0% | 35.9% |
| Working hours 09-17, legal clock | 2050 | 23:00 | 1.7% | 2.9% | 1.7% | 3.9% | 41.2% |
| Working hours 09-17, legal clock | 2100 | 23:00 | 1.8% | 2.3% | 1.8% | 3.7% | 52.0% |
| Depth of cut into waking day 07-23, legal clock | 2025 | 23:00 | 0.64 h | 0.75 h | 0.64 h | 0.76 h | 4.63 h |
| Depth of cut into waking day 07-23, legal clock | 2050 | 23:00 | 0.60 h | 0.67 h | 0.60 h | 0.73 h | 4.88 h |
| Depth of cut into waking day 07-23, legal clock | 2100 | 00:00 | 0.55 h | 0.55 h | 0.55 h | 0.68 h | 5.31 h |
| Depth of cut, smooth model, legal clock | 2025 | 23:00 | 0.84 h | 0.91 h | 0.84 h | 0.92 h | 4.83 h |
| Depth of cut, smooth model, legal clock | 2050 | 23:20 | 0.78 h | 0.81 h | 0.78 h | 0.89 h | 5.06 h |
| Depth of cut, smooth model, legal clock | 2100 | 23:50 | 0.66 h | 0.66 h | 0.70 h | 0.86 h | 5.46 h |
| Mean gap to local solar midnight | 2025 | 19:00 | 3.32 h | 4.79 h | 4.21 h | 3.77 h | 7.21 h |
| Mean gap to local solar midnight | 2050 | 19:30 | 3.25 h | 4.47 h | 3.89 h | 3.48 h | 7.53 h |
| Mean gap to local solar midnight | 2100 | 21:30 | 2.88 h | 3.87 h | 3.31 h | 2.95 h | 8.13 h |
| Mean gap to local sunrise | 2025 | 01:10 | 3.37 h | 3.50 h | 3.82 h | 4.33 h | 8.50 h |
| Mean gap to local sunrise | 2050 | 01:50 | 3.28 h | 3.56 h | 3.99 h | 4.56 h | 8.44 h |
| Mean gap to local sunrise | 2100 | 03:20 | 2.92 h | 3.76 h | 4.36 h | 5.04 h | 8.24 h |

| Continent | 2025 (millions) | 2050 | 2100 |
|---|---|---|---|
| Asia | 4816 | 5251 | 4571 |
| Africa | 1527 | 2433 | 3763 |
| Europe | 744 | 702 | 591 |
| North America | 611 | 681 | 702 |
| South America | 446 | 476 | 385 |
| Oceania | 47 | 58 | 73 |
