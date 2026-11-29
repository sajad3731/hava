# Hava (هوا)

[![Release](https://img.shields.io/github/v/release/sajad3731/hava)](https://github.com/sajad3731/hava/releases/latest) [![Downloads](https://img.shields.io/github/downloads/sajad3731/hava/latest/total)](https://github.com/sajad3731/hava/releases/latest) [![License](https://img.shields.io/github/license/sajad3731/hava)](LICENSE)

Native macOS 26 air-quality desktop widget and menu bar app showing the **current Air Quality Index (AQI)** and **today's average AQI** for your location, backed by official Iranian local sources inside Iran and Open-Meteo abroad.

| Small (Light) | Medium (Dark) | Large (Persian RTL) |
| --- | --- | --- |
| ![Small Light](docs/screenshots/widget_small_light_good_en.png) | ![Medium Dark](docs/screenshots/widget_medium_dark_very_unhealthy_en.png) | ![Large Persian](docs/screenshots/widget_large_light_fa.png) |

See [docs/design.md](docs/design.md) for previews across all widget sizes, light/dark modes, AQI bands, Persian RTL layout, and widget states.

---

## Features

- **Desktop Widget Panel (`NSPanel`)**: Borderless, non-activating desktop-level panel (above wallpaper/desktop icons, below normal windows) across all Spaces, excluded from Mission Control and Dock (`LSUIElement`).
  - Supports **Small** (`170×170`), **Medium** (`364×170`), and **Large** (`364×376`) macOS widget proportions.
  - Drag it anywhere at any time, like the system desktop widgets: it lands on the same 180pt grid as the macOS widgets, lines up next to them and the other Hava widgets, never overlaps them, and shows where it will land while you drag. Position and size are saved per display. Right-click for size, city, refresh, remove, hide, Settings and Quit. Supports multiple city widget instances.
- **Menu Bar Extra**: Displays a colored band indicator dot and current AQI number; clicking opens a popover with the large layout, refresh, city picker, edit toggle, and Settings.
- **macOS 26 Visual Design**:
  - Liquid Glass surface (`.glassEffect()`) with band-tinted `MeshGradient` backdrop and WCAG AA text contrast across all 6 US EPA AQI bands.
  - Atmospheric haze and particle field (`Canvas` + `TimelineView` at 15 fps) scaled to PM2.5, paused automatically when covered by windows, during display sleep, in Low Power Mode, or when Reduce Motion is enabled.
  - Circular `Gauge` with SF Pro Rounded numerals, Swift Charts hourly sparkline, pollutant sub-index/concentration chips with dominant pollutant highlight, health guidance, and custom vector city skylines (`CitySkylineShape`).
- **Localization (English & فارسی)**: System-following or manual override in Settings, with full RTL layout, Persian digits (`fa_IR`), and Jalali dates (`Calendar(identifier: .persian)`).
- **Resilient Refresh & Alerts**: Refreshes every 15 minutes, on system wake, and on network reconnection, with exponential backoff and disk caching in `~/Library/Application Support/Hava/`. Optional rate-limited notifications when crossing into Unhealthy (`151+`) or improving back to Moderate/Good.

---

## Data Sources

All endpoints and response shapes are documented in [docs/data-sources.md](docs/data-sources.md) with real saved fixtures in `Tests/Fixtures/`.

- **Tehran (`TehranAQCCProvider`)**: [airnow.tehran.ir](https://airnow.tehran.ir) — parses official current 3-hour/nowcast (`lblAqi3h`) and 24-hour (`lblAqi24h`, 11:00–11:00) values, 48-hour hourly chart data, 6 pollutant sub-indices (`OnlineAQI.aspx`), and 24 per-station live readings with coordinates (`OnlineAQI.aspx/GetPointList`) for nearest-station mode.
- **Other Iranian Cities (`DOEProvider`)**: [aqms.doe.ir](https://aqms.doe.ir/App/) — uses the SPA's guest token endpoint (`/Service/api/webapp_login/`) and `/Service/api/v2/AQI/Get/`, `/Service/api/v2/Station/GetStationsByStateId/`, `/Service/api/v1/Region/Get/` across 31 provinces and 259 regions. When a non-Tehran Iranian city has no live DOE station reporting, Hava falls back to Open-Meteo and clearly labels the reading as a model estimate (`Estimate (model data, not official)`).
- **International & Fallback (`OpenMeteoProvider`)**: [Open-Meteo Air Quality API](https://air-quality-api.open-meteo.com/v1/air-quality) — current `us_aqi`, hourly `us_aqi` mean from `00:00` to now for today's average, tomorrow's forecast average/max, and pollutant concentrations in `µg/m³` labeled as model data.

---

## Architecture & WidgetKit Later

Hava is built strictly with Apple system frameworks (`Foundation`, `SwiftUI`, `AppKit`, `CoreLocation`, `MapKit`, `Charts`, `Network`, `ServiceManagement`, `UserNotifications`) and zero third-party dependencies.

Because building a native **WidgetKit extension** requires Xcode.app and a signed provisioning profile (and this machine only has Command Line Tools installed), Hava ships as a desktop-level `NSPanel` + `MenuBarExtra` app. All data models, providers, parsers, localization, preferences, and SwiftUI views live in the standalone `HavaCore` SwiftPM library target so a future `WidgetKit` extension target can import `HavaCore` directly once Xcode and a Developer account are available.

---

## Build, Install & Test

Requires **macOS 26+** (`x86_64`) and Swift Command Line Tools (`6.2+`).

### Build and install to `~/Applications/Hava.app`

```zsh
./build.sh release
open ~/Applications/Hava.app
```

`build.sh` compiles `HavaApp` (`x86_64`), generates `AppIcon.icns` (with light/dark variants saved in `Resources/`), bundles `Info.plist`, `.lproj` localizations, and `Hava_HavaCore.bundle`, signs the app ad-hoc (`codesign --force --deep --sign -`), and installs it to `~/Applications/Hava.app`.

**Persian font:** the Persian UI uses IRANYekanX FaNum (Persian digit shapes built in). It is a proprietary font, so it is not in this repo: `build.sh` copies seven weights plus `FontLicense.txt` from a local licensed copy into `Contents/Resources/Fonts` (registered through `ATSApplicationFontsPath`). The default source is `~/Projects/OTHERS/FONTS/IRANYekanX(Pro)/Farsi numerals`; override it with `HAVA_PERSIAN_FONT_DIR`. Without it, Persian falls back to the system font.

**Moving and resizing:** drag the widget to move it, at any time. Right-click it to change its size (Small, Medium, Large), pick a city, refresh, remove an extra widget, hide it, open Settings or quit.

**Menu bar icon:** hidden by default; turn it on in Settings → Widgets. If the widget is hidden too, launch Hava again (Finder or Spotlight) to bring it back and open Settings.

### Live CLI check

```zsh
swift run hava-check
swift run hava-check --city Isfahan
swift run hava-check --city Tehran --nearest
```

### Tests

Verify all parsers, AQI bands, city search, and cache persistence against saved fixtures:

```zsh
swift run hava-check --fixtures
```

With Command Line Tools only (without Xcode.app), bare `swift test` cannot locate `Testing.framework` and `lib_TestingInterop.dylib` at runtime. You can run the Swift Testing suite directly by passing the CLT rpaths:

```zsh
swift test --arch x86_64 \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/usr/lib
```

---

## License

Released under the [MIT License](LICENSE). The IRANYekanX Persian font is proprietary and is not part of this repository or the release builds.
