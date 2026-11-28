import AppKit
import HavaCore

@MainActor
enum MenuBarBadgeRenderer {
    static func renderBadge(
        state: AirQualityMonitor.ViewState,
        language: AppLanguage,
        appearance: NSAppearance? = NSApp?.effectiveAppearance
    ) -> NSImage {
        let aqiValue: Int?
        let band: AQIBand?

        switch state {
        case .loaded(let r), .stale(let r, _):
            aqiValue = r.nowAQI
            band = r.band
        case .loading, .error, .needsLocation:
            aqiValue = nil
            band = nil
        }

        let labelString = aqiValue.map { HavaFormatter.integer($0, language: language) } ?? "—"
        let isDark = appearance?.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let dotColor: NSColor = band.map { AQITheme.nsColor(for: $0) } ?? NSColor.secondaryLabelColor
        let textColor: NSColor = if let band {
            menuBarTextColor(for: band, isDarkMenuBar: isDark)
        } else {
            isDark ? .white : .black
        }

        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let roundedFont: NSFont = if let desc = font.fontDescriptor.withDesign(.rounded) {
            NSFont(descriptor: desc, size: 12) ?? font
        } else {
            font
        }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: roundedFont,
            .foregroundColor: textColor
        ]
        let attributed = NSAttributedString(string: labelString, attributes: attrs)
        let textSize = attributed.size()

        let dotDiameter: CGFloat = 8
        let spacing: CGFloat = 5
        let horizontalPadding: CGFloat = 3
        let height: CGFloat = 18
        let width = ceil(horizontalPadding * 2 + dotDiameter + spacing + textSize.width)

        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            let dotRect = NSRect(
                x: horizontalPadding,
                y: (height - dotDiameter) / 2,
                width: dotDiameter,
                height: dotDiameter
            )
            dotColor.setFill()
            NSBezierPath(ovalIn: dotRect).fill()

            let textPoint = NSPoint(
                x: horizontalPadding + dotDiameter + spacing,
                y: (height - textSize.height) / 2
            )
            attributed.draw(at: textPoint)
            return true
        }
        image.isTemplate = false
        return image
    }

    private static func menuBarTextColor(for band: AQIBand, isDarkMenuBar: Bool) -> NSColor {
        switch band {
        case .good:
            return isDarkMenuBar
                ? NSColor(calibratedRed: 0.42, green: 0.94, blue: 0.65, alpha: 1)
                : NSColor(calibratedRed: 0.05, green: 0.48, blue: 0.24, alpha: 1)
        case .moderate:
            return isDarkMenuBar
                ? NSColor(calibratedRed: 1.0, green: 0.85, blue: 0.35, alpha: 1)
                : NSColor(calibratedRed: 0.55, green: 0.38, blue: 0.0, alpha: 1)
        case .unhealthyForSensitive:
            return isDarkMenuBar
                ? NSColor(calibratedRed: 1.0, green: 0.65, blue: 0.32, alpha: 1)
                : NSColor(calibratedRed: 0.72, green: 0.28, blue: 0.02, alpha: 1)
        case .unhealthy:
            return isDarkMenuBar
                ? NSColor(calibratedRed: 1.0, green: 0.46, blue: 0.46, alpha: 1)
                : NSColor(calibratedRed: 0.72, green: 0.08, blue: 0.08, alpha: 1)
        case .veryUnhealthy:
            return isDarkMenuBar
                ? NSColor(calibratedRed: 0.86, green: 0.62, blue: 1.0, alpha: 1)
                : NSColor(calibratedRed: 0.46, green: 0.14, blue: 0.62, alpha: 1)
        case .hazardous:
            return isDarkMenuBar
                ? NSColor(calibratedRed: 1.0, green: 0.52, blue: 0.62, alpha: 1)
                : NSColor(calibratedRed: 0.52, green: 0.04, blue: 0.14, alpha: 1)
        }
    }
}
