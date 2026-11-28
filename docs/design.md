# Hava Design System & Previews

Hava follows macOS 26 (Tahoe) widget aesthetics using Liquid Glass (`.glassEffect()`), band-driven `MeshGradient` tints, an adaptive PM2.5 atmospheric haze & particle field (`Canvas` + `TimelineView` at 15 fps, paused when covered, asleep, in Low Power Mode, or with Reduce Motion enabled), SF Pro Rounded tabular numerals, circular `Gauge` indicators, Swift Charts sparklines, and original vector city skylines.

## Sizes & Light / Dark Appearance

### Small (170 × 170 pt)

| Light | Dark | Persian (RTL) |
| --- | --- | --- |
| ![Small Light Good](screenshots/widget_small_light_good_en.png) | ![Small Dark Unhealthy](screenshots/widget_small_dark_unhealthy_en.png) | ![Small Dark Persian](screenshots/widget_small_dark_fa.png) |

### Medium (364 × 170 pt)

| Light | Dark | Persian (RTL) |
| --- | --- | --- |
| ![Medium Light Moderate](screenshots/widget_medium_light_moderate_en.png) | ![Medium Dark Very Unhealthy](screenshots/widget_medium_dark_very_unhealthy_en.png) | ![Medium Dark Persian](screenshots/widget_medium_dark_fa.png) |

### Large (364 × 376 pt)

| Light | Dark | Persian (RTL) |
| --- | --- | --- |
| ![Large Light Good](screenshots/widget_large_light_good_en.png) | ![Large Dark Unhealthy](screenshots/widget_large_dark_unhealthy_en.png) | ![Large Light Persian](screenshots/widget_large_light_fa.png) |

---

## All 6 US EPA AQI Bands

| Band | Light | Dark |
| --- | --- | --- |
| **Good (0–50)** · پاک | ![Good Light](screenshots/band_good_light.png) | ![Good Dark](screenshots/band_good_dark.png) |
| **Moderate (51–100)** · قابل قبول | ![Moderate Light](screenshots/band_moderate_light.png) | ![Moderate Dark](screenshots/band_moderate_dark.png) |
| **Unhealthy for Sensitive Groups (101–150)** · ناسالم برای گروههای حساس | ![Sensitive Light](screenshots/band_sensitive_light.png) | ![Sensitive Dark](screenshots/band_sensitive_dark.png) |
| **Unhealthy (151–200)** · ناسالم | ![Unhealthy Light](screenshots/band_unhealthy_light.png) | ![Unhealthy Dark](screenshots/band_unhealthy_dark.png) |
| **Very Unhealthy (201–300)** · بسیار ناسالم | ![Very Unhealthy Light](screenshots/band_very_unhealthy_light.png) | ![Very Unhealthy Dark](screenshots/band_very_unhealthy_dark.png) |
| **Hazardous (301–500)** · خطرناک | ![Hazardous Light](screenshots/band_hazardous_light.png) | ![Hazardous Dark](screenshots/band_hazardous_dark.png) |

---

## Widget States

| State | Preview |
| --- | --- |
| **Loading (Shimmer Skeleton)** | ![Loading](screenshots/state_loading.png) |
| **Stale (Cached Fallback)** | ![Stale](screenshots/state_stale.png) |
| **Error (With Retry & City Picker)** | ![Error](screenshots/state_error.png) |
| **No Location (City Picker CTA)** | ![Needs Location](screenshots/state_needs_location.png) |

---

## Accessibility & Performance

- **Color Independence:** Every band pairs color with its explicit text label, SF Symbol (`leaf`, `aqi.low`, `aqi.medium`, `aqi.high`, `facemask`, `exclamationmark.triangle`), and numeric value.
- **Reduce Transparency & Increase Contrast:** Switches `.glassEffect()` to high-contrast solid `.background` with an explicit border stroke.
- **Reduce Motion / Power / Occlusion:** Halts particle animation and shimmer sweeps completely when Reduce Motion or Low Power Mode is active, when displays sleep, or when normal windows cover ≥85% of the desktop widget (`CGWindowListCopyWindowInfo` + `NSWindow.OcclusionState`), keeping idle CPU at `0.0%` while covered.
- **VoiceOver:** Summarizes city, AQI score, band name, and relative reading age in both English and Persian.
