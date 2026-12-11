## 0.1.0

Initial release, for SPEC 1.0 draft 7 (https://earthmetrictime.org). The re-exported core
adds the draft 7 units of duration ("2 centi"), durations in words and moon labels.

- `EmtClock`: the face — label, `.534` reading with its point, day line, stamp, the calendar
  line (`Thursday · week 50 · Q4`) and the date in words (`the 11th Thursday of Q4 2026`).
  Ticks exactly when the reading changes; refreshes on resume; tap to switch 3 ↔ 5 digits.
- `EmtReading`, `EmtDayLine`, `EmtStampText`, `EmtFormatter`.
- `EmtColors`, `EmtTheme` and `EmtMetrics`: the shared design's colours and proportions.
- Numbers and stamps stay left to right in right-to-left locales.
