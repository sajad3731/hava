import Foundation

public enum AQIBand: Int, Codable, CaseIterable, Sendable, Comparable {
    case good = 0
    case moderate = 1
    case unhealthyForSensitive = 2
    case unhealthy = 3
    case veryUnhealthy = 4
    case hazardous = 5

    public static func < (lhs: AQIBand, rhs: AQIBand) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public static func from(aqi: Int) -> AQIBand {
        switch aqi {
        case ...50:
            return .good
        case 51...100:
            return .moderate
        case 101...150:
            return .unhealthyForSensitive
        case 151...200:
            return .unhealthy
        case 201...300:
            return .veryUnhealthy
        default:
            return .hazardous
        }
    }

    public var rangeText: String {
        switch self {
        case .good: "0–50"
        case .moderate: "51–100"
        case .unhealthyForSensitive: "101–150"
        case .unhealthy: "151–200"
        case .veryUnhealthy: "201–300"
        case .hazardous: "301–500"
        }
    }

    public var nameEn: String {
        switch self {
        case .good: "Good"
        case .moderate: "Moderate"
        case .unhealthyForSensitive: "Unhealthy for Sensitive Groups"
        case .unhealthy: "Unhealthy"
        case .veryUnhealthy: "Very Unhealthy"
        case .hazardous: "Hazardous"
        }
    }

    public var shortNameEn: String {
        switch self {
        case .good: "Good"
        case .moderate: "Moderate"
        case .unhealthyForSensitive: "Sensitive"
        case .unhealthy: "Unhealthy"
        case .veryUnhealthy: "Very Unhealthy"
        case .hazardous: "Hazardous"
        }
    }

    public var nameFa: String {
        switch self {
        case .good: "پاک"
        case .moderate: "قابل قبول"
        case .unhealthyForSensitive: "ناسالم برای گروههای حساس"
        case .unhealthy: "ناسالم"
        case .veryUnhealthy: "بسیار ناسالم"
        case .hazardous: "خطرناک"
        }
    }

    public var healthTipEn: String {
        switch self {
        case .good:
            "Air quality is satisfactory; enjoy outdoor activities."
        case .moderate:
            "Unusually sensitive people should consider limiting prolonged outdoor exertion."
        case .unhealthyForSensitive:
            "People with heart or lung disease, older adults, and children should reduce prolonged outdoor exertion."
        case .unhealthy:
            "Everyone may experience health effects; limit prolonged outdoor exertion."
        case .veryUnhealthy:
            "Health alert: everyone should avoid prolonged or heavy outdoor exertion."
        case .hazardous:
            "Emergency conditions: remain indoors and keep activity levels low."
        }
    }

    public var healthTipFa: String {
        switch self {
        case .good:
            "کیفیت هوا رضایت‌بخش است؛ از هوای پاک لذت ببرید."
        case .moderate:
            "افراد بسیار حساس در صورت امکان فعالیت‌های طولانی یا سنگین در فضای باز را کاهش دهند."
        case .unhealthyForSensitive:
            "افراد مبتلا به بیماری قلبی یا ریوی، سالمندان و کودکان فعالیت‌های طولانی یا سنگین خارج از منزل را کاهش دهند."
        case .unhealthy:
            "همه افراد به‌ویژه گروه‌های حساس از فعالیت‌های طولانی یا سنگین در فضای باز خودداری کنند."
        case .veryUnhealthy:
            "هشدار بهداشتی: همه افراد از هرگونه فعالیت بدنی در فضای باز خودداری کنند."
        case .hazardous:
            "شرایط اضطراری: در فضای بسته بمانید و فعالیت‌ها را به حداقل برسانید."
        }
    }

    public var symbolName: String {
        switch self {
        case .good: "leaf"
        case .moderate: "aqi.low"
        case .unhealthyForSensitive: "aqi.medium"
        case .unhealthy: "aqi.high"
        case .veryUnhealthy: "facemask"
        case .hazardous: "exclamationmark.triangle"
        }
    }

    /// Standard US EPA hex color for the band.
    public var epaHex: String {
        switch self {
        case .good: "#00E400"
        case .moderate: "#FFFF00"
        case .unhealthyForSensitive: "#FF7E00"
        case .unhealthy: "#FF0000"
        case .veryUnhealthy: "#8F3F97"
        case .hazardous: "#7E0023"
        }
    }

    /// Representative AQI value used when rendering debug band previews.
    public var previewSampleAQI: Int {
        switch self {
        case .good: 28
        case .moderate: 76
        case .unhealthyForSensitive: 124
        case .unhealthy: 172
        case .veryUnhealthy: 245
        case .hazardous: 365
        }
    }
}
