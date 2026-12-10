# Earth Metric Time — the look of the clock

This describes the Apple apps precisely enough that another platform (the Android app is
being built separately) can be brought into line. Everything here is implemented in
`Shared/Theme.swift`, `Shared/ClockFace.swift`, `Widgets/WidgetViews.swift` and
`tools/make_assets.py`; where this document and the code disagree, fix whichever is wrong.

> Nothing here has been seen on a screen. The sources were written without an Apple SDK
> (see `STATUS.md`), so sizes and spacings are first values to be tuned on a device, while
> the structure — what is on the face, in what order, in what colour — is the design.

## The idea: a point and a line

Someone looks at this fifty times a day. It should answer in one glance and otherwise stay
out of the way. So the face has two things on it and one colour.

- **The point.** The clock face form of the time is `.534`. The leading decimal point is
  drawn as a solid disc in the one accent colour, *sun*. It is the mark of the whole
  product: it is in front of the digits, it is the app icon, and it is the thing that moves.
- **The line.** The day is a horizontal line, `.000` at the left end and the next `.000` at
  the right. The part that has gone by is sun-coloured; the rest is a quiet track. The point
  rides just above the line at the present moment — a sun over a horizon, moving left to
  right once a day, the same for everyone on Earth.

Everything else (the stamp, the weekday, the week and quarter) is secondary text.
There are no hands, no dial, no seconds ticking, no gradients, no second accent colour.

## Colour

Two appearances, following the system setting. One accent. All text colours meet WCAG AA
(4.5:1) against the background of their appearance; the ratios below are computed by
`tools/make_assets.py`, which generates the asset catalog from this table.

| Token | Role | Light | Dark | Contrast on background (light / dark) |
|---|---|---|---|---|
| `EMTBackground` | page: paper by day, night ink by night | `#F6F2EA` | `#0B1220` | — |
| `EMTSurface` | cards, example boxes | `#FFFFFF` | `#141C2E` | — |
| `EMTPrimary` | digits, stamps | `#10182B` | `#F2EEE6` | 15.8 / 16.2 |
| `EMTSecondary` | calendar line, body text | `#4E586C` | `#A3ACBD` | 6.4 / 8.2 |
| `EMTTertiary` | small labels, ticks | `#5F6880` | `#7C879C` | 5.0 / 5.2 |
| `EMTSun` | the point; the elapsed part of the line; tint | `#AD4E08` | `#FFB23E` | 4.9 / 10.4 |
| `EMTTrack` | the rest of the line | `#DDD6C8` | `#2A3550` | decorative |

Rules: sun is used for the point, the elapsed line and interactive tint, and for nothing
else — never for text. The background is never pure black or pure white. Colour never
carries information by itself: the line is decorative and the digits say everything.

## Type

Two families, both the platform's own, so nothing is bundled and the clock looks native.

| Use | Apple | Android equivalent | Size, weight |
|---|---|---|---|
| The reading (digits) | SF Pro, tabular figures | Roboto / system sans, `tnum` | 104 pt on iPhone (scales with Dynamic Type, capped at 150), **Light (300)** |
| Extra digits (4th, 5th) | same | same | half the reading size, Light, secondary colour |
| Stamps and anything copyable | SF Mono | Roboto Mono / system monospace | text style (title3 on the face, body in lists), **Medium (500)** |
| Small labels (`EARTH METRIC TIME`) | SF Pro | system sans | caption, Semibold, upper case, tracking +1.4 pt, tertiary |
| Everything else | SF Pro | system sans | standard text styles, Regular |

Tabular (fixed-width) figures are required for the reading so the face does not shift when a
digit changes. Stamps are always monospaced, always shown verbatim, never auto-linked: a
stamp has the shape of an e-mail address (SPEC §4). In SwiftUI that means `Text(verbatim:)`.

The point is a disc of diameter **0.15 × the digit size**, sitting on the baseline like a
full stop, separated from the first digit by 0.05 × the digit size.

## The face (iPhone, iPad; the same block is used on the watch and in the Mac panel)

Left-aligned, in this order, top to bottom. Spacing between blocks is 0.12 × the digit size.

1. Label: `EARTH METRIC TIME`.
2. The reading: point, then three digits. `.534`
3. The day line, full width of the block:
   - track and elapsed part: a 4 pt capsule;
   - the point above it: a 12 pt disc, its centre over the present moment, 4 pt clear of the line;
   - nine ticks below, one per deciday (1 pt × 5 pt, tertiary at 60 %);
   - optionally a 2 pt secondary-coloured line below the ticks marking a stretch of the
     person's own day (first to last "My Day" time). It wraps past the right end when their
     day straddles `.000`.
4. The stamp, `2026@346.534`, monospaced title3, primary.
5. The calendar line, `Thursday · week 50 · Q4`, subheadline, secondary. Weeks and
   quarters are labels and count from 1 (SPEC §3a; the week is the ISO week); in the leap
   week the line reads `Friday · leap week`.
6. The day in words, `the 11th Thursday of Q4 2026` (`leap Friday 2026` in the leap week),
   footnote, tertiary.

Below a divider, set apart as a different kind of information: `YOUR TIME`, then the
ordinary local time, date and time-zone name. On iPhone the block is vertically centred,
24 pt margins, and never wider than 560 pt (so it stays a column on iPad).

**One interaction:** tapping the reading switches between three digits and five (`.534` ↔
`.53412`, the precision a seconds hand would have). The two extra digits are half-size and
secondary. The choice is remembered.

## Motion

Calm is the requirement. Nothing on the face moves faster than a digit changing.

- A digit change is a 0.6 s ease-in-out numeric roll (`contentTransition(.numericText())`),
  once every 86.4 s at three digits.
- The line and the point advance with each digit change: 0.1 % of the width per milliday,
  which is below what the eye notices. In widgets the system animates the line continuously.
- With Reduce Motion on, digits change without animation.
- No pulsing, blinking, or attention-seeking of any kind. The five-digit mode ticks every
  0.864 s and is deliberately opt-in.

## Widgets and complications

One rule governs them: **a widget never shows a digit it cannot vouch for.** A widget is not
running between refreshes and the system decides when refreshes happen, so each timeline
entry states how many digits it is entitled to show (`EMTWidgetTimelinePlanner`, in
`libs/swift`, tested). In normal use that is three. If the system stops refreshing the
widget, it drops to two digits, then one, then the date alone, then a neutral "open to
refresh" face. Each of those is exactly true while it is on screen, because a reading is
truncated, never rounded: `.53` names the hundredth of the day that contains the moment.

The day line in widgets is drawn by the system (`ProgressView(timerInterval:)`), which keeps
it moving without the widget running. It is the system's plain bar tinted sun — custom
drawing is not allowed for a system-animated bar — so it has no ticks and no riding point.

| Surface | Content |
|---|---|
| Small (Home Screen, StandBy, Mac) | label `EMT`; reading at 50 pt; day line; date stamp `2026@346`; `Thu · W50 · Q4` (`Fri · W53 · LW` in the leap week) |
| Medium | left: label, reading at 58 pt, day line. Right: full stamp, weekday, `week 50`, `Q4` (or `leap week`) |
| Lock Screen / watch circular | system ring filling through the day; digits `534` in the middle, 17 pt Medium |
| Lock Screen / watch rectangular, Smart Stack | `.534 EMT`; `2026@346 · Thu`; day line |
| Inline | `.534 · 2026@346` |
| Watch corner | digits `534`; date stamp curved along the bezel |
| Menu bar (Mac) | `.534` in the system menu-bar font, tabular figures |

A second widget, "Earth Metric Time, calm", shows two digits and changes every centiday
(14 min 24 s). It is there for people who want a quieter face, and because it stays inside
Apple's stated guidance on how often widget content should change (see `STATUS.md`).

In tinted and vibrant rendering (Lock Screen, StandBy at night, watch faces) the point and
the line take the system accent; everything else follows the system's monochrome treatment.
Where the system removes the widget's background and draws it on black (StandBy by day),
text is white and the point keeps its colour.

The watch app itself is drawn on true black rather than night ink, as watch apps are; the
text and accent colours are the dark-appearance values.

## Icon

Night ink, full bleed. The day line across the lower-middle (17 % to 83 % of the width, at
66 % of the height), sun-coloured up to `.534` and track-coloured after; the point above it
at `.534`, radius 13.5 % of the width. No text. Generated by `tools/make_assets.py`.

## Words

- The time alone in prose is `534 EMT` or `534emt`; on a face it is `.534`.
- Spoken, as the specification defines it: "five thirty-four E M T"; the suffix is always
  said (`505` "five oh five", `500` "five hundred", `041` "zero forty-one"). VoiceOver reads
  the face as one sentence — "five thirty-four E M T. Thursday, day 346 of 2026, week 50:
  the 11th Thursday of the fourth quarter." — rather than spelling out the stamp. `EMTSpoken` passes the specification's
  1 000 spoken vectors.
- The year is never called just "the year" where a person could take it for the Gregorian
  year: the explainer says so once, plainly, with the example `2026@368` (1 January 2027).

## Bringing another platform into line: the checklist

1. One accent colour with the two values above; paper and night-ink backgrounds.
2. The reading is point-then-digits, Light weight, tabular figures; the point is a 0.15 em
   accent disc on the baseline.
3. The day line with the point above it, ticks per deciday, elapsed part in the accent.
4. Stamp in monospace Medium directly under the line; calendar line under that; local time
   separated below.
5. Digits change with a 0.6 s roll and nothing else moves; honour the reduce-motion setting.
6. Widgets degrade by dropping digits, never by showing a stale one.
7. Same words, same spoken forms (port `EMTSpoken`, `EMTReading`, `EMTWidgetText`).
