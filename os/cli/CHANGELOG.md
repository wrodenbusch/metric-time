# Changelog — emt (command-line tool)

## 0.1.0 — unreleased

First release, implementing specification 1.0 draft 7.

- Print, convert and parse every EMT form; ISO 8601, Unix time and MJD in and out; `cal`,
  `watch`, `explain`, `filter`, `is`, `diff`, `add`; schedules through systemd timers, cron and
  at(1); `--set` sets the system clock (root; `--dry-run` shows what it would do).
- Draft 6: weeks and quarters shown counted from 1 (`cal`, `explain`, `fields`/`json`, `is`), dates
  in words (`--words`, `-f words-*`, read back as input) and `emt next "third Monday of the quarter"`.
- Draft 7: `emt add` accepts `dd`, `cd` and durations in words ("2 centi", "1 deciday"); `emt diff`
  takes `-u dd|cd` and writes words with `-w` (everyday names) or `--formal`; `-f words-moon`
  ("moon 13, day 11, 2026"), `moon`/`day_of_moon` in `fields` and `json`, `emt is moon=N
  day-of-moon=N`, and `explain` shows the moon and durations in words.
