import Foundation

public struct City: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: String
    public let nameEn: String
    public let nameFa: String
    public let provinceEn: String?
    public let provinceFa: String?
    public let countryCode: String
    public let latitude: Double
    public let longitude: Double
    public let doeStateId: Int?
    public let doeRegionId: Int?
    public let isTehranAQCC: Bool
    public let priority: Int

    public init(
        id: String,
        nameEn: String,
        nameFa: String,
        provinceEn: String? = nil,
        provinceFa: String? = nil,
        countryCode: String,
        latitude: Double,
        longitude: Double,
        doeStateId: Int? = nil,
        doeRegionId: Int? = nil,
        isTehranAQCC: Bool = false,
        priority: Int = 500
    ) {
        self.id = id
        self.nameEn = nameEn
        self.nameFa = nameFa
        self.provinceEn = provinceEn
        self.provinceFa = provinceFa
        self.countryCode = countryCode
        self.latitude = latitude
        self.longitude = longitude
        self.doeStateId = doeStateId
        self.doeRegionId = doeRegionId
        self.isTehranAQCC = isTehranAQCC
        self.priority = priority
    }

    public var isIran: Bool {
        countryCode.uppercased() == "IR"
    }

    public func toRequest(
        stationMode: StationMode = .cityIndex,
        preferredLanguageCode: String = "en"
    ) -> AQIRequest {
        AQIRequest(
            latitude: latitude,
            longitude: longitude,
            countryCode: countryCode,
            cityNameEn: nameEn,
            cityNameFa: nameFa,
            doeStateId: doeStateId,
            doeRegionId: doeRegionId,
            isTehranAQCC: isTehranAQCC,
            stationMode: stationMode,
            preferredLanguageCode: preferredLanguageCode
        )
    }
}

public enum CityCatalog {
    public static let allCities: [City] = loadCities()

    public static var tehran: City {
        allCities.first(where: { $0.id == "tehran" }) ?? City(
            id: "tehran",
            nameEn: "Tehran",
            nameFa: "تهران",
            provinceEn: "Tehran",
            provinceFa: "تهران",
            countryCode: "IR",
            latitude: 35.70418,
            longitude: 51.39467,
            doeStateId: 2,
            doeRegionId: 2,
            isTehranAQCC: true,
            priority: 1
        )
    }

    private static func loadCities() -> [City] {
        guard let url = HavaBundle.resourceBundle.url(forResource: "Cities", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([City].self, from: data) else {
            return []
        }
        return decoded
    }

    public static func search(_ query: String) -> [City] {
        let trimmed = normalizeSearch(query)
        guard !trimmed.isEmpty else { return allCities }
        return allCities.filter { city in
            normalizeSearch(city.nameEn).contains(trimmed)
                || normalizeSearch(city.nameFa).contains(trimmed)
                || (city.provinceEn.map { normalizeSearch($0).contains(trimmed) } ?? false)
                || (city.provinceFa.map { normalizeSearch($0).contains(trimmed) } ?? false)
        }
    }

    public static func find(byName query: String) -> City? {
        let normalized = normalizeSearch(query)
        guard !normalized.isEmpty else { return nil }
        if let exact = allCities.first(where: {
            normalizeSearch($0.nameEn) == normalized
                || normalizeSearch($0.nameFa) == normalized
                || normalizeSearch($0.id) == normalized
        }) {
            return exact
        }
        return search(query).first
    }

    /// Finds the nearest known Iranian city in the catalog for given coordinates (useful after CoreLocation reverse geocoding).
    public static func matchIranianCity(
        cityName: String?,
        latitude: Double,
        longitude: Double
    ) -> City? {
        if let cityName {
            let norm = normalizeSearch(cityName)
            if norm.contains("tehran") || norm.contains("تهران") {
                return tehran
            }
            if let exact = allCities.first(where: {
                $0.isIran && (normalizeSearch($0.nameEn) == norm || normalizeSearch($0.nameFa) == norm)
            }) {
                return exact
            }
        }
        let iranian = allCities.filter(\.isIran)
        var best: City?
        var bestDist = Double.infinity
        for city in iranian {
            let d = GeoMath.haversineKm(lat1: latitude, lon1: longitude, lat2: city.latitude, lon2: city.longitude)
            if d < bestDist {
                bestDist = d
                best = city
            }
        }
        return best
    }

    private static func normalizeSearch(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "ي", with: "ی")
            .replacingOccurrences(of: "ك", with: "ک")
            .replacingOccurrences(of: "\u{200c}", with: " ")
    }
}
