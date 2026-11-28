import AppKit
import HavaCore
import SwiftUI

@MainActor
enum PreviewScreenshotRenderer {
    static func renderAll(to directoryPath: String) {
        let outDir = URL(fileURLWithPath: directoryPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let bandsToCapture: [(band: AQIBand, slug: String)] = [
            (.good, "good"),
            (.moderate, "moderate"),
            (.unhealthyForSensitive, "sensitive"),
            (.unhealthy, "unhealthy"),
            (.veryUnhealthy, "very_unhealthy"),
            (.hazardous, "hazardous")
        ]

        // 1. Every size x light/dark x representative bands (English)
        for size in WidgetSizeFamily.allCases {
            for isDark in [false, true] {
                let modeSlug = isDark ? "dark" : "light"
                for bandItem in [bandsToCapture[0], bandsToCapture[1], bandsToCapture[3], bandsToCapture[4]] {
                    let reading = sampleReading(for: bandItem.band, language: .english)
                    renderCard(
                        state: .loaded(reading),
                        size: size,
                        language: .english,
                        isDark: isDark,
                        to: outDir.appendingPathComponent("widget_\(size.rawValue)_\(modeSlug)_\(bandItem.slug)_en.png")
                    )
                }
            }
        }

        // 2. All 6 bands on medium (light & dark)
        for bandItem in bandsToCapture {
            for isDark in [false, true] {
                let modeSlug = isDark ? "dark" : "light"
                let reading = sampleReading(for: bandItem.band, language: .english)
                renderCard(
                    state: .loaded(reading),
                    size: .medium,
                    language: .english,
                    isDark: isDark,
                    to: outDir.appendingPathComponent("band_\(bandItem.slug)_\(modeSlug).png")
                )
            }
        }

        // 3. Persian (RTL, Persian digits, Jalali dates, mixed µg/m³ unit) across all 3 sizes
        for size in WidgetSizeFamily.allCases {
            for isDark in [false, true] {
                let modeSlug = isDark ? "dark" : "light"
                let reading = sampleReading(for: .unhealthyForSensitive, language: .persian, useMicrograms: size == .large)
                renderCard(
                    state: .loaded(reading),
                    size: size,
                    language: .persian,
                    isDark: isDark,
                    to: outDir.appendingPathComponent("widget_\(size.rawValue)_\(modeSlug)_fa.png")
                )
            }
        }

        // 4. Widget states: loading, stale, error, needsLocation
        let staleReading = sampleReading(for: .moderate, language: .english)
        renderCard(state: .loading, size: .medium, language: .english, isDark: false, to: outDir.appendingPathComponent("state_loading.png"))
        renderCard(state: .stale(staleReading, error: "Network timeout"), size: .medium, language: .english, isDark: false, to: outDir.appendingPathComponent("state_stale.png"))
        renderCard(state: .error("Unable to reach airnow.tehran.ir"), size: .medium, language: .english, isDark: true, to: outDir.appendingPathComponent("state_error.png"))
        renderCard(state: .needsLocation, size: .medium, language: .english, isDark: false, to: outDir.appendingPathComponent("state_needs_location.png"))
    }

    private static func sampleReading(for band: AQIBand, language: AppLanguage, useMicrograms: Bool = false) -> AQIReading {
        let now = Date()
        let base = band.previewSampleAQI
        let hourly = (-14...0).map { offset -> HourlyAQIPoint in
            let dt = now.addingTimeInterval(TimeInterval(offset * 3600))
            let wave = Int((sin(Double(offset) * 0.55) * 16).rounded())
            return HourlyAQIPoint(date: dt, aqi: max(12, base + wave))
        }
        let unit: PollutantUnit = useMicrograms ? .microgramsPerCubicMeter : .aqiSubIndex
        let pollutants: [PollutantValue] = [
            PollutantValue(kind: .pm25, value: useMicrograms ? 44.8 : Double(base), unit: unit, isDominant: true),
            PollutantValue(kind: .pm10, value: useMicrograms ? 62.4 : Double(max(14, Int(Double(base) * 0.72))), unit: unit),
            PollutantValue(kind: .no2, value: useMicrograms ? 38.2 : Double(max(12, Int(Double(base) * 0.54))), unit: unit),
            PollutantValue(kind: .o3, value: useMicrograms ? 41.0 : 22, unit: unit),
            PollutantValue(kind: .so2, value: useMicrograms ? 14.5 : 19, unit: unit),
            PollutantValue(kind: .co, value: useMicrograms ? 420.0 : 28, unit: unit)
        ]
        return AQIReading(
            cityNameEn: "Tehran",
            cityNameFa: "تهران",
            countryCode: "IR",
            latitude: 35.70418,
            longitude: 51.39467,
            nowAQI: base,
            todayAverageAQI: max(10, base - 6),
            band: band,
            officialBandNameFa: band.nameFa,
            dominantPollutant: .pm25,
            pollutants: pollutants,
            hourlyHistory: hourly,
            nearestStations: [],
            tomorrowForecast: useMicrograms ? TomorrowForecast(
                averageAQI: max(15, base - 10),
                maxAQI: base + 5,
                sourceNoteEn: "Open-Meteo hourly model forecast",
                sourceNoteFa: "پیش‌بینی ساعتی مدل Open-Meteo"
            ) : nil,
            source: useMicrograms ? .openMeteo : .tehranAQCC,
            isOfficial: !useMicrograms,
            isModelEstimate: useMicrograms,
            semantics: useMicrograms ? .openMeteo : .tehranAQCC,
            observedAt: now.addingTimeInterval(-300),
            fetchedAt: now,
            sourceJalaliDateText: language.isPersian ? "شنبه ۱۴۰۵/۰۹/۰۷" : nil
        )
    }

    private static func renderCard(
        state: AirQualityMonitor.ViewState,
        size: WidgetSizeFamily,
        language: AppLanguage,
        isDark: Bool,
        to fileURL: URL
    ) {
        let padding: CGFloat = 20
        let totalSize = CGSize(width: size.size.width + padding * 2, height: size.size.height + padding * 2)

        let wallpaperColors: [Color] = isDark
            ? [Color(red: 0.08, green: 0.11, blue: 0.16), Color(red: 0.14, green: 0.10, blue: 0.19)]
            : [Color(red: 0.72, green: 0.84, blue: 0.94), Color(red: 0.88, green: 0.84, blue: 0.92)]

        let wrapped = ZStack {
            LinearGradient(colors: wallpaperColors, startPoint: .topLeading, endPoint: .bottomTrailing)
            WidgetCardView(
                state: state,
                sizeFamily: size,
                language: language,
                isEditing: false,
                isAnimationPaused: true,
                useMaterialBackdrop: true
            )
            .shadow(color: .black.opacity(isDark ? 0.45 : 0.18), radius: 14, y: 6)
        }
        .frame(width: totalSize.width, height: totalSize.height)
        .environment(\.colorScheme, isDark ? .dark : .light)

        let renderer = ImageRenderer(content: wrapped)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else { return }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: fileURL, options: .atomic)
        }
    }
}
