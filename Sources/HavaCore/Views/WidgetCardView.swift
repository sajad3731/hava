import Charts
import SwiftUI

public struct WidgetCardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let state: AirQualityMonitor.ViewState
    public let sizeFamily: WidgetSizeFamily
    public let language: AppLanguage
    public let isEditing: Bool
    public let isAnimationPaused: Bool
    public let canRemoveInEditMode: Bool
    public let onPickCity: () -> Void
    public let onRetry: () -> Void
    public let onSelectSize: ((WidgetSizeFamily) -> Void)?
    public let onDoneEditing: (() -> Void)?
    public let onRemoveWidget: (() -> Void)?
    public let onStartEditing: (() -> Void)?
    public let onHideWidget: (() -> Void)?

    public init(
        state: AirQualityMonitor.ViewState,
        sizeFamily: WidgetSizeFamily,
        language: AppLanguage,
        isEditing: Bool = false,
        isAnimationPaused: Bool = false,
        canRemoveInEditMode: Bool = false,
        onPickCity: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {},
        onSelectSize: ((WidgetSizeFamily) -> Void)? = nil,
        onDoneEditing: (() -> Void)? = nil,
        onRemoveWidget: (() -> Void)? = nil,
        onStartEditing: (() -> Void)? = nil,
        onHideWidget: (() -> Void)? = nil
    ) {
        self.state = state
        self.sizeFamily = sizeFamily
        self.language = language
        self.isEditing = isEditing
        self.isAnimationPaused = isAnimationPaused
        self.canRemoveInEditMode = canRemoveInEditMode
        self.onPickCity = onPickCity
        self.onRetry = onRetry
        self.onSelectSize = onSelectSize
        self.onDoneEditing = onDoneEditing
        self.onRemoveWidget = onRemoveWidget
        self.onStartEditing = onStartEditing
        self.onHideWidget = onHideWidget
    }

    private var activeBand: AQIBand {
        switch state {
        case .loaded(let r), .stale(let r, _):
            return r.band
        case .loading, .error, .needsLocation:
            return .good
        }
    }

    private var activePM25: Double {
        switch state {
        case .loaded(let r), .stale(let r, _):
            return r.pm25Indicator
        case .loading, .error, .needsLocation:
            return 12
        }
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: sizeFamily.cornerRadius, style: .continuous)
    }

    public var body: some View {
        ZStack {
            backgroundLayers
            contentLayers
                .padding(sizeFamily == .small ? 14 : 16)
        }
        .frame(width: sizeFamily.size.width, height: sizeFamily.size.height)
        .clipShape(cardShape)
        .modifier(LiquidGlassSurfaceModifier(band: activeBand, shape: cardShape, reduceTransparency: reduceTransparency))
        .overlay {
            if isEditing {
                editModeOverlay
            }
        }
        .contextMenu {
            if let onStartEditing, !isEditing {
                Button(HavaStrings.string("menu.edit_widget", language: language), action: onStartEditing)
            } else if let onDoneEditing, isEditing {
                Button(HavaStrings.string("menu.done_editing", language: language), action: onDoneEditing)
            }
            if let onSelectSize {
                Menu(HavaStrings.string("settings.widget_size", language: language)) {
                    Button(HavaStrings.string("settings.size_small", language: language)) { onSelectSize(.small) }
                    Button(HavaStrings.string("settings.size_medium", language: language)) { onSelectSize(.medium) }
                    Button(HavaStrings.string("settings.size_large", language: language)) { onSelectSize(.large) }
                }
            }
            Button(HavaStrings.string("status.choose_city", language: language), action: onPickCity)
            Button(HavaStrings.string("status.refresh", language: language), action: onRetry)
            if let onHideWidget {
                Divider()
                Button(HavaStrings.string("menu.hide_widget", language: language), action: onHideWidget)
            }
        }
        .opacity(isStaleState ? 0.86 : 1.0)
        .environment(\.locale, language.locale)
        .environment(\.layoutDirection, language.layoutDirection)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var editModeOverlay: some View {
        ZStack(alignment: .top) {
            cardShape
                .strokeBorder(Color.accentColor.opacity(0.9), lineWidth: 2)

            HStack(spacing: 4) {
                if let onSelectSize {
                    ForEach(WidgetSizeFamily.allCases, id: \.self) { fam in
                        Button {
                            onSelectSize(fam)
                        } label: {
                            Text(shortSizeTag(fam))
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    fam == sizeFamily ? Color.accentColor : Color.clear,
                                    in: Capsule()
                                )
                                .foregroundStyle(fam == sizeFamily ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 2)

                if canRemoveInEditMode, let onRemoveWidget {
                    Button(action: onRemoveWidget) {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                }

                if let onDoneEditing {
                    Button(action: onDoneEditing) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.regularMaterial, in: Capsule())
            .padding(8)
        }
    }

    private func shortSizeTag(_ family: WidgetSizeFamily) -> String {
        switch family {
        case .small: language.isPersian ? "ک" : "S"
        case .medium: language.isPersian ? "م" : "M"
        case .large: language.isPersian ? "ب" : "L"
        }
    }

    private var isStaleState: Bool {
        if case .stale = state { return true }
        return false
    }

    @ViewBuilder
    private var backgroundLayers: some View {
        let colors = AQITheme.meshColors(for: activeBand, colorScheme: colorScheme)
        if reduceTransparency {
            Rectangle().fill(colors[0])
        } else {
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                    [0.0, 0.5], [0.5, 0.5], [1.0, 0.5],
                    [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                ],
                colors: colors
            )
            .opacity(colorScheme == .dark ? 0.82 : 0.72)
        }

        if let skylineKind = currentSkylineKind {
            GeometryReader { geo in
                CitySkylineShape(kind: skylineKind)
                    .fill(
                        LinearGradient(
                            colors: [
                                (colorScheme == .dark ? Color.white : AQITheme.accentColor(for: activeBand)).opacity(0.16),
                                .clear
                            ],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(height: geo.size.height * (sizeFamily == .large ? 0.24 : 0.34))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }

        AtmosphereLayerView(pm25: activePM25, band: activeBand, isPaused: isAnimationPaused)
    }

    private var currentSkylineKind: CitySkylineKind? {
        switch state {
        case .loaded(let r), .stale(let r, _):
            return CitySkylineKind.from(cityNameEn: r.cityNameEn, cityNameFa: r.cityNameFa)
        default:
            return nil
        }
    }

    @ViewBuilder
    private var contentLayers: some View {
        switch state {
        case .loading:
            loadingView
        case .needsLocation:
            needsLocationView
        case .error(let msg):
            errorView(message: msg)
        case .loaded(let reading):
            readingView(reading, isStale: false)
        case .stale(let reading, _):
            readingView(reading, isStale: true)
        }
    }

    @ViewBuilder
    private func readingView(_ reading: AQIReading, isStale: Bool) -> some View {
        switch sizeFamily {
        case .small:
            smallLayout(reading, isStale: isStale)
        case .medium:
            mediumLayout(reading, isStale: isStale)
        case .large:
            largeLayout(reading, isStale: isStale)
        }
    }

    private func smallLayout(_ r: AQIReading, isStale: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                locationHeader(r, compact: true)
                Spacer(minLength: 4)
                bandIcon(r.band)
            }

            Spacer(minLength: 2)

            HStack(alignment: .center, spacing: 10) {
                aqiGauge(r)
                VStack(alignment: .leading, spacing: 2) {
                    Text(HavaFormatter.bandName(for: r, language: language))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AQITheme.badgeTextColor(for: r.band, colorScheme: colorScheme))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)

                    if let today = r.todayAverageAQI {
                        HStack(spacing: 3) {
                            Text(HavaStrings.string("aqi.today", language: language))
                            Text(HavaFormatter.integer(today, language: language))
                                .fontWeight(.semibold)
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 2)

            HStack(spacing: 4) {
                if isStale || r.isStale {
                    Image(systemName: "clock.badge.exclamationmark")
                        .font(.caption2)
                }
                Text(HavaFormatter.relativeAge(from: r.observedAt, language: language))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    private func mediumLayout(_ r: AQIReading, isStale: Bool) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    locationHeader(r, compact: false)
                    Spacer(minLength: 4)
                }

                HStack(alignment: .center, spacing: 12) {
                    aqiGauge(r)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            bandIcon(r.band)
                            Text(HavaFormatter.bandName(for: r, language: language))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AQITheme.badgeTextColor(for: r.band, colorScheme: colorScheme))
                                .lineLimit(2)
                                .minimumScaleFactor(0.82)
                        }

                        todayAndTrendRow(r)
                    }
                }

                Spacer(minLength: 0)

                sourceFooter(r, isStale: isStale, compact: true)
            }

            if !r.hourlyHistory.isEmpty {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(HavaStrings.string("aqi.hourly_trend", language: language))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    sparkline(r.hourlyHistory)
                        .frame(width: 118, height: 84)
                }
            }
        }
    }

    private func largeLayout(_ r: AQIReading, isStale: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                locationHeader(r, compact: false)
                Spacer()
                bandPill(r)
            }

            HStack(alignment: .center, spacing: 14) {
                aqiGauge(r, size: 74)

                VStack(alignment: .leading, spacing: 4) {
                    todayAndTrendRow(r)

                    Text(language.isPersian ? r.band.healthTipFa : r.band.healthTipEn)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !r.hourlyHistory.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(HavaStrings.string("aqi.hourly_trend", language: language))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let forecast = r.tomorrowForecast {
                            Text("\(HavaStrings.string("aqi.tomorrow", language: language)): ~\(HavaFormatter.integer(forecast.averageAQI, language: language))")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    sparkline(r.hourlyHistory)
                        .frame(height: 62)
                }
            } else if let forecast = r.tomorrowForecast {
                HStack {
                    Label(
                        "\(HavaStrings.string("aqi.tomorrow", language: language)): \(HavaFormatter.integer(forecast.averageAQI, language: language))",
                        systemImage: "calendar"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if !r.pollutants.isEmpty {
                pollutantChips(r.pollutants)
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 3) {
                Text(language.isPersian ? "\(r.semantics.nowLabelFa) · \(r.semantics.todayLabelFa)" : "\(r.semantics.nowLabelEn) · \(r.semantics.todayLabelEn)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                sourceFooter(r, isStale: isStale, compact: false)
            }
        }
    }

    private func locationHeader(_ r: AQIReading, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(HavaFormatter.cityName(for: r, language: language))
                    .font(compact ? .subheadline.weight(.semibold) : .headline.weight(.semibold))
                    .lineLimit(1)
                if r.isModelEstimate {
                    Image(systemName: "waveform.path.ecg")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .help(HavaStrings.string("aqi.estimate_not_official", language: language))
                }
            }
            if let st = HavaFormatter.stationName(for: r, language: language) {
                Text(st)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private func aqiGauge(_ r: AQIReading, size: CGFloat = 62) -> some View {
        let clamped = min(max(Double(r.nowAQI), 0), 500)
        return Gauge(value: clamped, in: 0...350) {
            EmptyView()
        } currentValueLabel: {
            Text(HavaFormatter.integer(r.nowAQI, language: language))
                .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(r.nowAQI)))
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(AQITheme.gaugeGradient(for: r.band))
        .frame(width: size, height: size)
        .scaleEffect(size / 54.0)
        .frame(width: size, height: size)
        .help(language.isPersian ? r.semantics.nowLabelFa : r.semantics.nowLabelEn)
    }

    @ViewBuilder
    private func bandIcon(_ band: AQIBand) -> some View {
        let img = Image(systemName: band.symbolName)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AQITheme.badgeTextColor(for: band, colorScheme: colorScheme))
        if reduceMotion {
            img
        } else {
            img.symbolEffect(.pulse.byLayer, options: .nonRepeating, value: band)
        }
    }

    private func bandPill(_ r: AQIReading) -> some View {
        HStack(spacing: 5) {
            bandIcon(r.band)
            Text(HavaFormatter.bandName(for: r, language: language))
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(AQITheme.badgeTextColor(for: r.band, colorScheme: colorScheme))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private func todayAndTrendRow(_ r: AQIReading) -> some View {
        HStack(spacing: 8) {
            if let today = r.todayAverageAQI {
                HStack(spacing: 3) {
                    Text(HavaStrings.string("aqi.today", language: language))
                        .foregroundStyle(.secondary)
                    Text(HavaFormatter.integer(today, language: language))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
                .font(.caption)
                .help(language.isPersian ? r.semantics.todayLabelFa : r.semantics.todayLabelEn)
            }

            if let delta = r.trendDelta, delta != 0 {
                HStack(spacing: 2) {
                    Image(systemName: delta > 0 ? "arrow.up.right" : "arrow.down.right")
                    Text(HavaFormatter.integer(abs(delta), language: language))
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(delta > 0 ? Color.orange : Color.green)
            }
        }
    }

    private func sparkline(_ points: [HourlyAQIPoint]) -> some View {
        let recent = Array(points.suffix(24))
        return Chart(recent) { point in
            let bandColor = AQITheme.accentColor(for: AQIBand.from(aqi: point.aqi))
            AreaMark(
                x: .value("Time", point.date),
                y: .value("AQI", point.aqi)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(
                LinearGradient(
                    colors: [bandColor.opacity(0.32), bandColor.opacity(0.03)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            LineMark(
                x: .value("Time", point.date),
                y: .value("AQI", point.aqi)
            )
            .interpolationMethod(.catmullRom)
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
            .foregroundStyle(bandColor)

            PointMark(
                x: .value("Time", point.date),
                y: .value("AQI", point.aqi)
            )
            .symbolSize(point.id == recent.last?.id ? 26 : 0)
            .foregroundStyle(bandColor)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
    }

    private func pollutantChips(_ pollutants: [PollutantValue]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
            ForEach(pollutants.prefix(6)) { p in
                HStack(spacing: 4) {
                    Text(p.kind.symbolText)
                        .font(.caption2.weight(p.isDominant ? .bold : .medium))
                    Spacer(minLength: 2)
                    Text(formatPollutant(p))
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    p.isDominant
                        ? AnyShapeStyle(AQITheme.accentColor(for: activeBand).opacity(0.22))
                        : AnyShapeStyle(.ultraThinMaterial),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay {
                    if p.isDominant {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(AQITheme.accentColor(for: activeBand).opacity(0.5), lineWidth: 1)
                    }
                }
            }
        }
    }

    private func formatPollutant(_ p: PollutantValue) -> String {
        switch p.unit {
        case .aqiSubIndex:
            return HavaFormatter.integer(Int(p.value.rounded()), language: language)
        case .microgramsPerCubicMeter:
            return "\(HavaFormatter.decimal(p.value, decimals: 1, language: language)) \(p.unit.labelEn)"
        }
    }

    private func sourceFooter(_ r: AQIReading, isStale: Bool, compact: Bool) -> some View {
        HStack(spacing: 6) {
            if r.isModelEstimate {
                Text(HavaStrings.string("aqi.estimate_not_official", language: language))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Text(HavaFormatter.sourceName(for: r, language: language))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Spacer(minLength: 4)

            if isStale || r.isStale {
                Image(systemName: "clock.badge.exclamationmark")
            }

            let timeText = compact
                ? HavaFormatter.relativeAge(from: r.observedAt, language: language)
                : "\(HavaFormatter.relativeAge(from: r.observedAt, language: language)) · \(r.sourceJalaliDateText ?? HavaFormatter.shortDate(r.observedAt, language: language, timeZone: r.countryCode == "IR" ? ParsingHelpers.tehranTimeZone : nil))"
            Text(timeText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private var loadingView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(.quaternary)
                    .frame(width: 96, height: 14)
                Spacer()
            }
            Spacer()
            HStack(spacing: 12) {
                Circle()
                    .fill(.quaternary)
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 6) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(.quaternary)
                        .frame(width: 110, height: 14)
                    Text(HavaStrings.string("status.loading", language: language))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
    }

    private var needsLocationView: some View {
        VStack(spacing: 10) {
            Image(systemName: "location.slash")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(HavaStrings.string("status.location_needed", language: language))
                .font(.caption)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button(HavaStrings.string("status.choose_city", language: language), action: onPickCity)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorView(message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "wifi.exclamationmark")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(HavaStrings.string("status.unavailable", language: language))
                .font(.subheadline.weight(.semibold))
            Text(message)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Button(HavaStrings.string("status.retry", language: language), action: onRetry)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button(HavaStrings.string("status.choose_city", language: language), action: onPickCity)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var accessibilitySummary: String {
        switch state {
        case .loading:
            return HavaStrings.string("status.loading", language: language)
        case .needsLocation:
            return HavaStrings.string("status.location_needed", language: language)
        case .error(let msg):
            return "\(HavaStrings.string("status.unavailable", language: language)): \(msg)"
        case .loaded(let r), .stale(let r, _):
            let city = HavaFormatter.cityName(for: r, language: language)
            let num = HavaFormatter.integer(r.nowAQI, language: language)
            let band = HavaFormatter.bandName(for: r, language: language)
            let age = HavaFormatter.relativeAge(from: r.observedAt, language: language)
            return "\(city), AQI \(num), \(band), \(age)"
        }
    }
}

private struct LiquidGlassSurfaceModifier<S: Shape>: ViewModifier {
    let band: AQIBand
    let shape: S
    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(.background, in: shape)
        } else {
            content
                .glassEffect(.regular.tint(AQITheme.accentColor(for: band).opacity(0.12)), in: shape)
        }
    }
}
