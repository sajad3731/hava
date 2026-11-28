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

    public var body: some View {
        if shouldAnimate {
            TimelineView(.animation(minimumInterval: 1.0 / 16.0, paused: false)) { timeline in
                canvas(time: timeline.date.timeIntervalSinceReferenceDate)
            }
        } else {
            canvas(time: 0)
        }
    }

    private func canvas(time: TimeInterval) -> some View {
        let normalized = min(max(pm25 / 150.0, 0.08), 1.0)
        let particleCount = Int(8 + normalized * 30)
        let hazeOpacity = 0.04 + normalized * 0.22
        let tint = colorScheme == .dark ? Color.white : AQITheme.accentColor(for: band)

        return Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }

            // Soft layered haze band that thickens as PM2.5 rises
            let mistRect = CGRect(
                x: 0,
                y: size.height * (0.42 - normalized * 0.14),
                width: size.width,
                height: size.height * 0.65
            )
            context.fill(
                Path(mistRect),
                with: .linearGradient(
                    Gradient(colors: [
                        .clear,
                        tint.opacity(hazeOpacity * 0.6),
                        tint.opacity(hazeOpacity)
                    ]),
                    startPoint: CGPoint(x: size.width * 0.5, y: mistRect.minY),
                    endPoint: CGPoint(x: size.width * 0.5, y: size.height)
                )
            )

            // Floating breeze/particulate motes
            for i in 0..<particleCount {
                let seed = Double(i) * 1.6180339887
                let baseX = fract(sin(seed * 12.9898) * 43758.5453)
                let baseY = fract(sin(seed * 78.233) * 19341.123)
                let speed = 0.012 + fract(seed * 3.17) * 0.025
                let driftX = fract(baseX + time * speed)
                let bobY = baseY + sin(time * 0.6 + seed) * 0.025

                let px = driftX * size.width
                let py = max(0, min(1, bobY)) * size.height
                let radius = 1.1 + normalized * 2.2 * fract(seed * 5.1)
                let alpha = (0.12 + normalized * 0.24) * (0.5 + 0.5 * sin(time + seed))

                let dotRect = CGRect(x: px - radius, y: py - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: dotRect), with: .color(tint.opacity(alpha)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func fract(_ value: Double) -> Double {
        value - floor(value)
    }
}
