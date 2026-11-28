import SwiftUI

public enum AQITheme {
    public static func accentColor(for band: AQIBand) -> Color {
        switch band {
        case .good:
            Color(red: 0.12, green: 0.72, blue: 0.42)
        case .moderate:
            Color(red: 0.85, green: 0.65, blue: 0.08)
        case .unhealthyForSensitive:
            Color(red: 0.94, green: 0.45, blue: 0.12)
        case .unhealthy:
            Color(red: 0.88, green: 0.22, blue: 0.22)
        case .veryUnhealthy:
            Color(red: 0.58, green: 0.24, blue: 0.72)
        case .hazardous:
            Color(red: 0.56, green: 0.08, blue: 0.18)
        }
    }

    public static func nsColor(for band: AQIBand) -> NSColor {
        switch band {
        case .good:
            NSColor(calibratedRed: 0.12, green: 0.72, blue: 0.42, alpha: 1)
        case .moderate:
            NSColor(calibratedRed: 0.86, green: 0.66, blue: 0.08, alpha: 1)
        case .unhealthyForSensitive:
            NSColor(calibratedRed: 0.94, green: 0.45, blue: 0.12, alpha: 1)
        case .unhealthy:
            NSColor(calibratedRed: 0.88, green: 0.22, blue: 0.22, alpha: 1)
        case .veryUnhealthy:
            NSColor(calibratedRed: 0.58, green: 0.24, blue: 0.72, alpha: 1)
        case .hazardous:
            NSColor(calibratedRed: 0.56, green: 0.08, blue: 0.18, alpha: 1)
        }
    }

    /// High-contrast text color for badges/chips colored with band accent.
    public static func badgeTextColor(for band: AQIBand, colorScheme: ColorScheme) -> Color {
        switch band {
        case .moderate:
            colorScheme == .dark ? Color(red: 1.0, green: 0.86, blue: 0.36) : Color(red: 0.48, green: 0.34, blue: 0.0)
        case .good:
            colorScheme == .dark ? Color(red: 0.38, green: 0.92, blue: 0.62) : Color(red: 0.04, green: 0.42, blue: 0.22)
        case .unhealthyForSensitive:
            colorScheme == .dark ? Color(red: 1.0, green: 0.65, blue: 0.32) : Color(red: 0.62, green: 0.24, blue: 0.02)
        case .unhealthy:
            colorScheme == .dark ? Color(red: 1.0, green: 0.48, blue: 0.48) : Color(red: 0.66, green: 0.08, blue: 0.08)
        case .veryUnhealthy:
            colorScheme == .dark ? Color(red: 0.86, green: 0.62, blue: 1.0) : Color(red: 0.42, green: 0.12, blue: 0.56)
        case .hazardous:
            colorScheme == .dark ? Color(red: 1.0, green: 0.54, blue: 0.62) : Color(red: 0.46, green: 0.04, blue: 0.12)
        }
    }

    /// 3x3 MeshGradient palette tuned per band & color scheme for WCAG AA readability.
    public static func meshColors(for band: AQIBand, colorScheme: ColorScheme, phase: Double = 0) -> [Color] {
        let isDark = colorScheme == .dark
        let base: (Color, Color, Color)
        switch band {
        case .good:
            base = isDark
                ? (Color(red: 0.05, green: 0.22, blue: 0.20), Color(red: 0.07, green: 0.32, blue: 0.28), Color(red: 0.08, green: 0.18, blue: 0.30))
                : (Color(red: 0.78, green: 0.95, blue: 0.90), Color(red: 0.86, green: 0.97, blue: 0.92), Color(red: 0.78, green: 0.90, blue: 0.98))
        case .moderate:
            base = isDark
                ? (Color(red: 0.26, green: 0.21, blue: 0.06), Color(red: 0.34, green: 0.26, blue: 0.08), Color(red: 0.20, green: 0.19, blue: 0.12))
                : (Color(red: 0.98, green: 0.93, blue: 0.76), Color(red: 0.99, green: 0.96, blue: 0.84), Color(red: 0.94, green: 0.90, blue: 0.76))
        case .unhealthyForSensitive:
            base = isDark
                ? (Color(red: 0.32, green: 0.15, blue: 0.05), Color(red: 0.40, green: 0.19, blue: 0.07), Color(red: 0.24, green: 0.12, blue: 0.09))
                : (Color(red: 0.99, green: 0.84, blue: 0.72), Color(red: 1.0, green: 0.90, blue: 0.80), Color(red: 0.96, green: 0.80, blue: 0.74))
        case .unhealthy:
            base = isDark
                ? (Color(red: 0.34, green: 0.08, blue: 0.09), Color(red: 0.44, green: 0.11, blue: 0.12), Color(red: 0.24, green: 0.07, blue: 0.13))
                : (Color(red: 0.98, green: 0.78, blue: 0.78), Color(red: 1.0, green: 0.86, blue: 0.85), Color(red: 0.95, green: 0.76, blue: 0.82))
        case .veryUnhealthy:
            base = isDark
                ? (Color(red: 0.24, green: 0.09, blue: 0.32), Color(red: 0.32, green: 0.12, blue: 0.42), Color(red: 0.16, green: 0.09, blue: 0.26))
                : (Color(red: 0.90, green: 0.80, blue: 0.96), Color(red: 0.94, green: 0.87, blue: 0.98), Color(red: 0.84, green: 0.78, blue: 0.94))
        case .hazardous:
            base = isDark
                ? (Color(red: 0.28, green: 0.04, blue: 0.09), Color(red: 0.38, green: 0.06, blue: 0.12), Color(red: 0.18, green: 0.04, blue: 0.08))
                : (Color(red: 0.90, green: 0.72, blue: 0.76), Color(red: 0.95, green: 0.80, blue: 0.82), Color(red: 0.84, green: 0.68, blue: 0.74))
        }

        let shift = sin(phase) * 0.04
        let c1 = base.0.opacity(0.95 + shift)
        let c2 = base.1
        let c3 = base.2.opacity(0.95 - shift)
        return [
            c1, c2, c3,
            c2, c3, c1,
            c3, c1, c2
        ]
    }

    public static func gaugeGradient(for band: AQIBand) -> Gradient {
        let accent = accentColor(for: band)
        return Gradient(colors: [accent.opacity(0.75), accent])
    }
}
