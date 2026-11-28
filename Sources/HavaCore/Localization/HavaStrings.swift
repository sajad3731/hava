import Foundation
import SwiftUI

public enum HavaBundle {
    public static let resourceBundle: Bundle = {
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("Hava_HavaCore.bundle"),
            Bundle.main.bundleURL.appendingPathComponent("Hava_HavaCore.bundle")
        ]
        for candidate in candidates {
            if let url = candidate, let bundle = Bundle(url: url) {
                return bundle
            }
        }
        return Bundle.module
    }()
}

public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case system
    case english = "en"
    case persian = "fa"

    public var resolvedCode: String {
        switch self {
        case .english:
            return "en"
        case .persian:
            return "fa"
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.lowercased().hasPrefix("fa") ? "fa" : "en"
        }
    }

    public var isPersian: Bool {
        resolvedCode == "fa"
    }

    public var locale: Locale {
        isPersian ? Locale(identifier: "fa_IR") : Locale(identifier: "en_US")
    }

    public var layoutDirection: LayoutDirection {
        isPersian ? .rightToLeft : .leftToRight
    }
}

public enum HavaStrings {
    public static func string(_ key: String, language: AppLanguage) -> String {
        let code = language.resolvedCode
        if let bundle = lprojBundle(code: code) {
            let localized = bundle.localizedString(forKey: key, value: nil, table: "Localizable")
            if localized != key {
                return localized
            }
        }
        return Bundle.main.localizedString(forKey: key, value: key, table: "Localizable")
    }

    public static func format(_ key: String, language: AppLanguage, _ args: CVarArg...) -> String {
        let template = string(key, language: language)
        return String(format: template, locale: language.locale, arguments: args)
    }

    private static func lprojBundle(code: String) -> Bundle? {
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let b = Bundle(path: path) {
            return b
        }
        if let path = HavaBundle.resourceBundle.path(forResource: code, ofType: "lproj"),
           let b = Bundle(path: path) {
            return b
        }
        return nil
    }
}

public enum HavaFormatter {
    public static func integer(_ value: Int, language: AppLanguage) -> String {
        let formatter = NumberFormatter()
        formatter.locale = language.locale
        formatter.numberStyle = .none
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    public static func decimal(_ value: Double, decimals: Int = 1, language: AppLanguage) -> String {
        let formatter = NumberFormatter()
        formatter.locale = language.locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = decimals
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.\(decimals)f", value)
    }

    public static func time(_ date: Date, language: AppLanguage, timeZone: TimeZone? = nil) -> String {
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.calendar = language.isPersian ? Calendar(identifier: .persian) : Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone ?? .current
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    public static func shortDate(_ date: Date, language: AppLanguage, timeZone: TimeZone? = nil) -> String {
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.calendar = language.isPersian ? Calendar(identifier: .persian) : Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone ?? .current
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    public static func relativeAge(from date: Date?, now: Date = Date(), language: AppLanguage) -> String {
        guard let date else {
            return HavaStrings.string("status.time_unknown", language: language)
        }
        return relativeAge(from: date, now: now, language: language)
    }

    public static func relativeAge(from date: Date, now: Date = Date(), language: AppLanguage) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        let minutes = seconds / 60
        if minutes < 1 {
            return HavaStrings.string("status.updated_just_now", language: language)
        } else if minutes < 60 {
            let num = integer(minutes, language: language)
            return HavaStrings.format("status.updated_minutes_ago", language: language, num)
        } else {
            let hours = max(1, minutes / 60)
            let num = integer(hours, language: language)
            return HavaStrings.format("status.updated_hours_ago", language: language, num)
        }
    }

    public static func cityName(for reading: AQIReading, language: AppLanguage) -> String {
        language.isPersian ? reading.cityNameFa : reading.cityNameEn
    }

    public static func stationName(for reading: AQIReading, language: AppLanguage) -> String? {
        language.isPersian ? reading.stationNameFa : reading.stationNameEn
    }

    public static func bandName(for reading: AQIReading, language: AppLanguage) -> String {
        if language.isPersian {
            return reading.officialBandNameFa ?? reading.band.nameFa
        }
        return reading.band.nameEn
    }

    public static func sourceName(for reading: AQIReading, language: AppLanguage) -> String {
        language.isPersian ? reading.source.displayNameFa : reading.source.displayNameEn
    }
}
