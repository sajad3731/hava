import Foundation

public enum GeoMath {
    public static func haversineKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let earthRadiusKm = 6371.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return earthRadiusKm * c
    }
}

public enum ParsingHelpers {
    public static let tehranTimeZone = TimeZone(identifier: "Asia/Tehran") ?? TimeZone(secondsFromGMT: 12600)!

    /// Converts Persian (`۰-۹`) and Arabic-Indic (`٠-٩`) digits to ASCII `0-9`.
    public static func normalizeDigits(_ input: String) -> String {
        var result = String()
        result.reserveCapacity(input.count)
        for scalar in input.unicodeScalars {
            switch scalar.value {
            case 0x06F0...0x06F9:
                result.unicodeScalars.append(UnicodeScalar(scalar.value - 0x06F0 + 0x30)!)
            case 0x0660...0x0669:
                result.unicodeScalars.append(UnicodeScalar(scalar.value - 0x0660 + 0x30)!)
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    public static func stripHTMLTags(_ html: String) -> String {
        let noTags = html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let decoded = noTags
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
        return decoded
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Extracts text content inside an HTML element matching `id="<id>"`, handling nested tags of the same name.
    public static func elementText(id: String, in html: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: id)
        let pattern = "<([a-zA-Z0-9]+)\\b[^>]*\\bid=[\"']\(escaped)[\"'][^>]*>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let nsRange = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: nsRange),
              let tagRange = Range(match.range(at: 1), in: html),
              let openEnd = Range(match.range, in: html)?.upperBound else {
            return nil
        }
        let tagName = String(html[tagRange]).lowercased()
        let openPattern = "<\(tagName)\\b[^>]*>"
        let closePattern = "</\(tagName)>"
        guard let tokenRegex = try? NSRegularExpression(
            pattern: "\(openPattern)|\(closePattern)",
            options: [.caseInsensitive]
        ) else {
            return nil
        }

        var depth = 1
        var searchStart = openEnd
        while searchStart < html.endIndex {
            let remRange = NSRange(searchStart..<html.endIndex, in: html)
            guard let next = tokenRegex.firstMatch(in: html, options: [], range: remRange),
                  let foundRange = Range(next.range, in: html) else {
                break
            }
            let token = html[foundRange].lowercased()
            if token.hasPrefix("</") {
                depth -= 1
                if depth == 0 {
                    return stripHTMLTags(String(html[openEnd..<foundRange.lowerBound]))
                }
            } else if !token.hasSuffix("/>") {
                depth += 1
            }
            searchStart = foundRange.upperBound
        }
        return nil
    }

    public static func firstInteger(in text: String?) -> Int? {
        guard let text else { return nil }
        let normalized = normalizeDigits(text)
        guard let match = normalized.range(of: #"\d+"#, options: .regularExpression) else {
            return nil
        }
        return Int(normalized[match])
    }

    public static func parsePollutantKind(_ raw: String?) -> PollutantKind? {
        guard let raw else { return nil }
        let cleaned = normalizeDigits(raw)
            .uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: ".", with: "")
        if cleaned.contains("PM25") { return .pm25 }
        if cleaned.contains("PM10") { return .pm10 }
        if cleaned.contains("NO2") { return .no2 }
        if cleaned.contains("SO2") { return .so2 }
        if cleaned.contains("O3") { return .o3 }
        if cleaned.contains("CO") { return .co }
        return nil
    }

    /// Estimates US EPA AQI sub-index from µg/m³ concentration to identify dominant pollutant.
    public static func approximateEPASubIndex(for kind: PollutantKind, microgramsPerCubicMeter value: Double) -> Double {
        let breakpoints: [(cLow: Double, cHigh: Double, iLow: Double, iHigh: Double)]
        let adjustedValue: Double
        switch kind {
        case .pm25:
            adjustedValue = value
            breakpoints = [
                (0, 9.0, 0, 50), (9.1, 35.4, 51, 100), (35.5, 55.4, 101, 150),
                (55.5, 125.4, 151, 200), (125.5, 225.4, 201, 300), (225.5, 325.4, 301, 400)
            ]
        case .pm10:
            adjustedValue = value
            breakpoints = [
                (0, 54, 0, 50), (55, 154, 51, 100), (155, 254, 101, 150),
                (255, 354, 151, 200), (355, 424, 201, 300), (425, 504, 301, 400)
            ]
        case .o3:
            adjustedValue = value / 1.96 // ppb
            breakpoints = [
                (0, 54, 0, 50), (55, 70, 51, 100), (71, 85, 101, 150),
                (86, 105, 151, 200), (106, 200, 201, 300)
            ]
        case .no2:
            adjustedValue = value / 1.88 // ppb
            breakpoints = [
                (0, 53, 0, 50), (54, 100, 51, 100), (101, 360, 101, 150),
                (361, 649, 151, 200), (650, 1249, 201, 300)
            ]
        case .so2:
            adjustedValue = value / 2.62 // ppb
            breakpoints = [
                (0, 35, 0, 50), (36, 75, 51, 100), (76, 185, 101, 150),
                (186, 304, 151, 200), (305, 604, 201, 300)
            ]
        case .co:
            adjustedValue = value / 1145.0 // ppm
            breakpoints = [
                (0, 4.4, 0, 50), (4.5, 9.4, 51, 100), (9.5, 12.4, 101, 150),
                (12.5, 15.4, 151, 200), (15.5, 30.4, 201, 300)
            ]
        }
        for bp in breakpoints where adjustedValue <= bp.cHigh {
            let clamped = max(adjustedValue, bp.cLow)
            return ((bp.iHigh - bp.iLow) / (bp.cHigh - bp.cLow)) * (clamped - bp.cLow) + bp.iLow
        }
        return 350
    }
}
