import SwiftUI

public struct AtmosphereLayerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    public let pm25: Double
    public let band: AQIBand
    public let isPaused: Bool

    public init(pm25: Double, band: AQIBand, isPaused: Bool = false) {
        self.pm25 = pm25
        self.band = band
        self.isPaused = isPaused
    }

    private var shouldAnimate: Bool {
        !reduceMotion && !isPaused && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private var normalizedDensity: Double {
        min(max(pm25 / 150.0, 0.08), 1.0)
    }

    private var tintColor: Color {
        colorScheme == .dark ? .white : AQITheme.accentColor(for: band)
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            staticMistLayer
            particleFieldLayer
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var staticMistLayer: some View {
        let normalized = normalizedDensity
        let hazeOpacity = 0.04 + normalized * 0.22
        let tint = tintColor

        return LinearGradient(
            colors: [
                .clear,
                tint.opacity(hazeOpacity * 0.55),
                tint.opacity(hazeOpacity)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(maxHeight: 130 + normalized * 60)
    }

    @ViewBuilder
    private var particleFieldLayer: some View {
        if shouldAnimate {
            TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { timeline in
                ParticleCanvas(
                    time: timeline.date.timeIntervalSinceReferenceDate,
                    normalizedDensity: normalizedDensity,
                    tint: tintColor
                )
            }
            .drawingGroup()
        } else {
            ParticleCanvas(
                time: 0,
                normalizedDensity: normalizedDensity,
                tint: tintColor
            )
        }
    }
}

private struct ParticleCanvas: View {
    let time: TimeInterval
    let normalizedDensity: Double
    let tint: Color

    var body: some View {
        let particleCount = Int(8 + normalizedDensity * 18)
        Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { context, size in
            guard size.width > 0, size.height > 0 else { return }

            for i in 0..<particleCount {
                let seed = Double(i) * 1.6180339887
                let baseX = fract(sin(seed * 12.9898) * 43758.5453)
                let baseY = fract(sin(seed * 78.233) * 19341.123)
                let speed = 0.012 + fract(seed * 3.17) * 0.025
                let driftX = fract(baseX + time * speed)
                let bobY = baseY + sin(time * 0.6 + seed) * 0.025

                let px = driftX * size.width
                let py = max(0, min(1, bobY)) * size.height
                let radius = 1.1 + normalizedDensity * 2.1 * fract(seed * 5.1)
                let alpha = (0.14 + normalizedDensity * 0.24) * (0.5 + 0.5 * sin(time + seed))

                let dotRect = CGRect(x: px - radius, y: py - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: dotRect), with: .color(tint.opacity(alpha)))
            }
        }
    }

    private func fract(_ value: Double) -> Double {
        value - floor(value)
    }
}
