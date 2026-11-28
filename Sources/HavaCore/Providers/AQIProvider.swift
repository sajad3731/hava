import Foundation

public struct AQIRequest: Sendable, Equatable {
    public let latitude: Double
    public let longitude: Double
    public let countryCode: String
    public let cityNameEn: String?
    public let cityNameFa: String?
    public let doeStateId: Int?
    public let doeRegionId: Int?
    public let isTehranAQCC: Bool
    public let stationMode: StationMode
    public let preferredLanguageCode: String

    public init(
        latitude: Double,
        longitude: Double,
        countryCode: String,
        cityNameEn: String? = nil,
        cityNameFa: String? = nil,
        doeStateId: Int? = nil,
        doeRegionId: Int? = nil,
        isTehranAQCC: Bool = false,
        stationMode: StationMode = .cityIndex,
        preferredLanguageCode: String = "en"
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.countryCode = countryCode
        self.cityNameEn = cityNameEn
        self.cityNameFa = cityNameFa
        self.doeStateId = doeStateId
        self.doeRegionId = doeRegionId
        self.isTehranAQCC = isTehranAQCC
        self.stationMode = stationMode
        self.preferredLanguageCode = preferredLanguageCode
    }

    public var isIran: Bool {
        countryCode.uppercased() == "IR"
    }

    public var cacheKey: String {
        if isTehranAQCC {
            return "tehran-\(stationMode.rawValue)"
        }
        if let doeStateId, let doeRegionId {
            return "doe-\(doeStateId)-\(doeRegionId)-\(stationMode.rawValue)"
        }
        let latKey = String(format: "%.2f", latitude)
        let lonKey = String(format: "%.2f", longitude)
        return "geo-\(latKey)-\(lonKey)-\(stationMode.rawValue)"
    }
}

public enum ProviderError: Error, LocalizedError, Sendable, Equatable {
    case networkUnavailable
    case httpStatus(Int)
    case timeout
    case parsingFailed(String)
    case noDataForLocation
    case unauthorized
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .networkUnavailable: "Network connection unavailable"
        case .httpStatus(let code): "Server returned HTTP \(code)"
        case .timeout: "Request timed out"
        case .parsingFailed(let detail): "Failed to parse response: \(detail)"
        case .noDataForLocation: "No air quality readings available for this location"
        case .unauthorized: "Authentication failed"
        case .cancelled: "Request was cancelled"
        }
    }
}

public protocol AQIProvider: Sendable {
    var kind: DataSourceKind { get }
    func fetchReading(for request: AQIRequest) async throws -> AQIReading
}
