import SwiftUI

public enum CitySkylineKind: Sendable {
    case tehran
    case isfahan
    case mashhad
    case shiraz
    case paris
    case london
    case generic

    public static func from(cityNameEn: String, cityNameFa: String) -> CitySkylineKind {
        let lower = cityNameEn.lowercased()
        if lower.contains("tehran") || cityNameFa.contains("تهران") { return .tehran }
        if lower.contains("isfahan") || lower.contains("esfahan") || cityNameFa.contains("اصفهان") { return .isfahan }
        if lower.contains("mashhad") || cityNameFa.contains("مشهد") { return .mashhad }
        if lower.contains("shiraz") || cityNameFa.contains("شیراز") { return .shiraz }
        if lower.contains("paris") || cityNameFa.contains("پاریس") { return .paris }
        if lower.contains("london") || cityNameFa.contains("لندن") { return .london }
        return .generic
    }
}

public struct CitySkylineShape: Shape {
    public let kind: CitySkylineKind

    public init(kind: CitySkylineKind) {
        self.kind = kind
    }

    public func path(in rect: CGRect) -> Path {
        switch kind {
        case .tehran:
            return tehranPath(in: rect)
        case .isfahan:
            return isfahanPath(in: rect)
        case .mashhad:
            return mashhadPath(in: rect)
        case .shiraz:
            return shirazPath(in: rect)
        case .paris:
            return parisPath(in: rect)
        case .london:
            return londonPath(in: rect)
        case .generic:
            return genericPath(in: rect)
        }
    }

    private func tehranPath(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let y0 = rect.maxY
        var p = Path()

        // Alborz mountain ridge in background
        p.move(to: CGPoint(x: 0, y: y0))
        p.addLine(to: CGPoint(x: 0, y: y0 - h * 0.34))
        p.addLine(to: CGPoint(x: w * 0.14, y: y0 - h * 0.56))
        p.addLine(to: CGPoint(x: w * 0.28, y: y0 - h * 0.40))
        p.addLine(to: CGPoint(x: w * 0.44, y: y0 - h * 0.62))
        p.addLine(to: CGPoint(x: w * 0.58, y: y0 - h * 0.44))
        p.addLine(to: CGPoint(x: w * 0.78, y: y0 - h * 0.68))
        p.addLine(to: CGPoint(x: w, y: y0 - h * 0.36))
        p.addLine(to: CGPoint(x: w, y: y0))
        p.closeSubpath()

        // Milad Tower silhouette (left-center)
        let mx = w * 0.26
        p.move(to: CGPoint(x: mx - w * 0.022, y: y0))
        p.addLine(to: CGPoint(x: mx - w * 0.012, y: y0 - h * 0.58))
        p.addLine(to: CGPoint(x: mx - w * 0.036, y: y0 - h * 0.65))
        p.addLine(to: CGPoint(x: mx - w * 0.028, y: y0 - h * 0.74))
        p.addLine(to: CGPoint(x: mx - w * 0.005, y: y0 - h * 0.78))
        p.addLine(to: CGPoint(x: mx, y: y0 - h * 0.96))
        p.addLine(to: CGPoint(x: mx + w * 0.005, y: y0 - h * 0.78))
        p.addLine(to: CGPoint(x: mx + w * 0.028, y: y0 - h * 0.74))
        p.addLine(to: CGPoint(x: mx + w * 0.036, y: y0 - h * 0.65))
        p.addLine(to: CGPoint(x: mx + w * 0.012, y: y0 - h * 0.58))
        p.addLine(to: CGPoint(x: mx + w * 0.022, y: y0))
        p.closeSubpath()

        // Azadi Tower arch silhouette (right-center)
        let ax = w * 0.70
        let aw = w * 0.16
        let ah = h * 0.48
        p.move(to: CGPoint(x: ax - aw * 0.5, y: y0))
        p.addQuadCurve(
            to: CGPoint(x: ax - aw * 0.16, y: y0 - ah),
            control: CGPoint(x: ax - aw * 0.25, y: y0 - ah * 0.55)
        )
        p.addLine(to: CGPoint(x: ax + aw * 0.16, y: y0 - ah))
        p.addQuadCurve(
            to: CGPoint(x: ax + aw * 0.5, y: y0),
            control: CGPoint(x: ax + aw * 0.25, y: y0 - ah * 0.55)
        )
        p.addLine(to: CGPoint(x: ax + aw * 0.20, y: y0))
        p.addQuadCurve(
            to: CGPoint(x: ax - aw * 0.20, y: y0),
            control: CGPoint(x: ax, y: y0 - ah * 0.68)
        )
        p.closeSubpath()

        return p
    }

    private func isfahanPath(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let y0 = rect.maxY
        var p = Path()

        // Bridge deck + arches across bottom
        let archCount = 6
        let archSpan = w / CGFloat(archCount)
        p.move(to: CGPoint(x: 0, y: y0))
        for i in 0..<archCount {
            let xStart = CGFloat(i) * archSpan
            p.addLine(to: CGPoint(x: xStart + archSpan * 0.12, y: y0))
            p.addQuadCurve(
                to: CGPoint(x: xStart + archSpan * 0.88, y: y0),
                control: CGPoint(x: xStart + archSpan * 0.50, y: y0 - h * 0.34)
            )
            p.addLine(to: CGPoint(x: xStart + archSpan, y: y0))
        }
        p.addLine(to: CGPoint(x: w, y: y0 - h * 0.28))
        p.addLine(to: CGPoint(x: 0, y: y0 - h * 0.28))
        p.closeSubpath()

        // Dome + minarets
        let dx = w * 0.50
        p.move(to: CGPoint(x: dx - w * 0.10, y: y0 - h * 0.26))
        p.addQuadCurve(
            to: CGPoint(x: dx, y: y0 - h * 0.72),
            control: CGPoint(x: dx - w * 0.11, y: y0 - h * 0.62)
        )
        p.addQuadCurve(
            to: CGPoint(x: dx + w * 0.10, y: y0 - h * 0.26),
            control: CGPoint(x: dx + w * 0.11, y: y0 - h * 0.62)
        )
        p.closeSubpath()

        for offset in [-w * 0.16, w * 0.16] {
            let cx = dx + offset
            p.addRect(CGRect(x: cx - w * 0.015, y: y0 - h * 0.80, width: w * 0.03, height: h * 0.54))
        }

        return p
    }

    private func mashhadPath(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let y0 = rect.maxY
        var p = Path()

        p.addRect(CGRect(x: 0, y: y0 - h * 0.22, width: w, height: h * 0.22))
        let cx = w * 0.52
        // Dome
        p.move(to: CGPoint(x: cx - w * 0.09, y: y0 - h * 0.22))
        p.addQuadCurve(
            to: CGPoint(x: cx, y: y0 - h * 0.74),
            control: CGPoint(x: cx - w * 0.10, y: y0 - h * 0.60)
        )
        p.addQuadCurve(
            to: CGPoint(x: cx + w * 0.09, y: y0 - h * 0.22),
            control: CGPoint(x: cx + w * 0.10, y: y0 - h * 0.60)
        )
        p.closeSubpath()
        p.addRect(CGRect(x: cx - w * 0.005, y: y0 - h * 0.85, width: w * 0.01, height: h * 0.14))

        for offset in [-w * 0.18, w * 0.18] {
            let mx = cx + offset
            p.addRect(CGRect(x: mx - w * 0.014, y: y0 - h * 0.88, width: w * 0.028, height: h * 0.66))
        }
        return p
    }

    private func shirazPath(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let y0 = rect.maxY
        var p = Path()

        p.addRect(CGRect(x: 0, y: y0 - h * 0.18, width: w, height: h * 0.18))
        // Columns (Persepolis inspiration)
        for i in 0..<5 {
            let x = w * (0.24 + CGFloat(i) * 0.11)
            let colH = (i == 2) ? h * 0.68 : h * 0.58
            p.addRect(CGRect(x: x, y: y0 - colH, width: w * 0.028, height: colH))
        }
        // Cypress silhouette
        let tx = w * 0.82
        p.move(to: CGPoint(x: tx, y: y0 - h * 0.86))
        p.addQuadCurve(to: CGPoint(x: tx + w * 0.04, y: y0 - h * 0.18), control: CGPoint(x: tx + w * 0.055, y: y0 - h * 0.45))
        p.addLine(to: CGPoint(x: tx - w * 0.04, y: y0 - h * 0.18))
        p.addQuadCurve(to: CGPoint(x: tx, y: y0 - h * 0.86), control: CGPoint(x: tx - w * 0.055, y: y0 - h * 0.45))
        p.closeSubpath()
        return p
    }

    private func parisPath(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let y0 = rect.maxY
        var p = Path()

        p.addRect(CGRect(x: 0, y: y0 - h * 0.24, width: w * 0.38, height: h * 0.24))
        p.addRect(CGRect(x: w * 0.62, y: y0 - h * 0.28, width: w * 0.38, height: h * 0.28))

        let cx = w * 0.50
        p.move(to: CGPoint(x: cx - w * 0.10, y: y0))
        p.addQuadCurve(to: CGPoint(x: cx - w * 0.012, y: y0 - h * 0.88), control: CGPoint(x: cx - w * 0.03, y: y0 - h * 0.45))
        p.addLine(to: CGPoint(x: cx, y: y0 - h * 0.96))
        p.addLine(to: CGPoint(x: cx + w * 0.012, y: y0 - h * 0.88))
        p.addQuadCurve(to: CGPoint(x: cx + w * 0.10, y: y0), control: CGPoint(x: cx + w * 0.03, y: y0 - h * 0.45))
        p.addLine(to: CGPoint(x: cx + w * 0.045, y: y0))
        p.addQuadCurve(to: CGPoint(x: cx - w * 0.045, y: y0), control: CGPoint(x: cx, y: y0 - h * 0.26))
        p.closeSubpath()
        return p
    }

    private func londonPath(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let y0 = rect.maxY
        var p = Path()

        p.addRect(CGRect(x: 0, y: y0 - h * 0.24, width: w, height: h * 0.24))
        // Clock tower
        let tx = w * 0.24
        p.addRect(CGRect(x: tx - w * 0.03, y: y0 - h * 0.72, width: w * 0.06, height: h * 0.72))
        p.move(to: CGPoint(x: tx - w * 0.03, y: y0 - h * 0.72))
        p.addLine(to: CGPoint(x: tx, y: y0 - h * 0.92))
        p.addLine(to: CGPoint(x: tx + w * 0.03, y: y0 - h * 0.72))
        p.closeSubpath()

        // Shard
        let sx = w * 0.74
        p.move(to: CGPoint(x: sx - w * 0.05, y: y0))
        p.addLine(to: CGPoint(x: sx, y: y0 - h * 0.95))
        p.addLine(to: CGPoint(x: sx + w * 0.05, y: y0))
        p.closeSubpath()

        // Eye arc
        p.addEllipse(in: CGRect(x: w * 0.46, y: y0 - h * 0.64, width: h * 0.56, height: h * 0.56))
        return p
    }

    private func genericPath(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let y0 = rect.maxY
        var p = Path()

        // Gentle ridge + crisp buildings
        p.move(to: CGPoint(x: 0, y: y0))
        p.addLine(to: CGPoint(x: 0, y: y0 - h * 0.28))
        p.addQuadCurve(to: CGPoint(x: w * 0.55, y: y0 - h * 0.34), control: CGPoint(x: w * 0.25, y: y0 - h * 0.54))
        p.addQuadCurve(to: CGPoint(x: w, y: y0 - h * 0.26), control: CGPoint(x: w * 0.80, y: y0 - h * 0.48))
        p.addLine(to: CGPoint(x: w, y: y0))
        p.closeSubpath()

        let bars: [(CGFloat, CGFloat, CGFloat)] = [
            (0.12, 0.07, 0.42), (0.21, 0.08, 0.58), (0.31, 0.06, 0.48),
            (0.56, 0.07, 0.64), (0.65, 0.08, 0.52), (0.76, 0.06, 0.40)
        ]
        for (xFrac, wFrac, hFrac) in bars {
            p.addRect(CGRect(x: w * xFrac, y: y0 - h * hFrac, width: w * wFrac, height: h * hFrac))
        }
        return p
    }
}
