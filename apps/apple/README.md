# Earth Metric Time for iPhone, Apple Watch and Mac

A clock that shows the time as a fraction of the day — `.534` — and the date as a year and
a day number — `2026@346` — the same everywhere on Earth. An iPhone/iPad app (clock,
converter, "My Day in EMT", a short explainer), Home Screen, Lock Screen and StandBy
widgets, an Apple Watch app with complications and a Smart Stack card, and a Mac menu-bar
clock. No network, no analytics.

**Status: UNTESTED.** These sources have never been compiled; see [`STATUS.md`](STATUS.md).

| Read | For |
|---|---|
| [`STATUS.md`](STATUS.md) | what has and has not been verified, and the widget-refresh trade-off |
| [`BUILD-ON-MAC.md`](BUILD-ON-MAC.md) | generating the Xcode project, building, running, screenshots, and what is likeliest to break |
| [`DESIGN.md`](DESIGN.md) | the look: the point, the day line, colour, type, motion |

```
project.yml      XcodeGen description of six targets (three apps, three widget extensions)
Shared/          theme, the clock face, the day line, the converter views, colour and icon assets
iOS/             the iPhone and iPad app
Widgets/         the widget extension, compiled for iOS, watchOS and macOS
Watch/           the Apple Watch app
Mac/             the menu-bar app
tools/           make_assets.py regenerates Shared/Assets.xcassets from the design tokens
```

The arithmetic lives in the Swift library at [`../../libs/swift`](../../libs/swift)
(`EarthMetricTime`), the wording and app logic in the local package [`EMTKit`](EMTKit); both
are tested on Linux. On a Mac:

```sh
brew install xcodegen
cd apps/apple && xcodegen generate && open EarthMetricTime.xcodeproj
```
