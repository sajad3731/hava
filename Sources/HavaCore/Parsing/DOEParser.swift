import Foundation

public struct DOELoginResponse: Decodable, Sendable {
    public let accessToken: String
    public let tokenType: String
    public let expiresIn: Int

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
    }
}

public struct DOERegionDTO: Codable, Sendable, Equatable {
    public let regionId: Int
    public let regionNameEn: String?
    public let regionNameFa: String?
    public let stateId: Int

    enum CodingKeys: String, CodingKey {
        case regionId
        case regionNameEn = "regionName_En"
        case regionNameFa = "regionName_Fa"
        case stateId
    }
}

public struct DOEStationDTO: Codable, Sendable, Equatable {
    public let stationId: Int
    public let stationNameEn: String?
    public let stationNameFa: String?
    public let latitude: Double?
    public let longitude: Double?
    public let stateId: Int
    public let ownerId: Int?

    enum CodingKeys: String, CodingKey {
        case stationId, latitude, longitude, stateId, ownerId
        case stationNameEn = "stationName_En"
        case stationNameFa = "stationName_Fa"
    }
}

public struct DOEAQIRowDTO: Codable, Sendable, Equatable {
    public let id: Int
    public let stateId: Int
    public let regionId: Int
    public let stationId: Int
    public let co: Double?
    public let o3: Double?
    public let nO2: Double?
    public let sO2: Double?
    public let pM10: Double?
    public let pM2_5: Double?
    public let aqi: Double?
    public let aqI11: Double?
    public let aqI11Last: Double?
    public let date: String?

    enum CodingKeys: String, CodingKey {
        case id, stateId, regionId, stationId, co, o3, nO2, sO2, pM10, pM2_5, aqi, aqI11, date
        case aqI11Last = "aqI11_Last"
    }
}

public enum DOEParser {
    public static func parseLogin(_ data: Data) throws -> DOELoginResponse {
        try JSONDecoder().decode(DOELoginResponse.self, from: data)
    }

    public static func parseRegions(_ data: Data) throws -> [DOERegionDTO] {
        try JSONDecoder().decode([DOERegionDTO].self, from: data)
    }

    public static func parseStations(_ data: Data) throws -> [DOEStationDTO] {
        try JSONDecoder().decode([DOEStationDTO].self, from: data)
    }

    public static func parseAQIRows(_ data: Data) throws -> [DOEAQIRowDTO] {
        try JSONDecoder().decode([DOEAQIRowDTO].self, from: data)
    }

    public static func buildReading(
        rows: [DOEAQIRowDTO],
        stations: [DOEStationDTO],
        regions: [DOERegionDTO],
        request: AQIRequest
    ) throws -> AQIReading {
        let stateId = request.doeStateId ?? rows.first?.stateId ?? 0
        let stationById = Dictionary(stations.map { ($0.stationId, $0) }, uniquingKeysWith: { first, _ in first })
        let regionById = Dictionary(regions.map { ($0.regionId, $0) }, uniquingKeysWith: { first, _ in first })

        // Build nearby stations list with live AQI values when available.
        let stationRows = rows.filter { $0.stationId > 0 }
        var stationReadings: [AQIStationReading] = []
        for row in stationRows {
            guard let st = stationById[row.stationId],
                  let lat = st.latitude, let lon = st.longitude,
                  lat != 0, lon != 0 else {
                continue
            }
            let dist = GeoMath.haversineKm(lat1: request.latitude, lon1: request.longitude, lat2: lat, lon2: lon)
            let aqiInt = row.aqi.map { Int($0.rounded()) }
            let dom = dominantPollutant(from: row)
            stationReadings.append(
                AQIStationReading(
                    id: "doe-\(row.stationId)",
                    nameEn: (st.stationNameEn?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "Station \(row.stationId)",
                    nameFa: (st.stationNameFa?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "ایستگاه \(row.stationId)",
                    latitude: lat,
                    longitude: lon,
                    aqi: aqiInt,
                    dominantPollutant: dom,
                    distanceKm: dist
                )
            )
        }
        stationReadings.sort { ($0.distanceKm ?? .infinity) < ($1.distanceKm ?? .infinity) }

        let targetRegionId = request.doeRegionId ?? inferRegionId(
            rows: rows,
            stations: stations,
            latitude: request.latitude,
            longitude: request.longitude
        )

        var selectedRow: DOEAQIRowDTO?
        var selectedStation: AQIStationReading?

        if request.stationMode == .nearestStation {
            if let nearest = stationReadings.first(where: { $0.aqi != nil }),
               let stId = Int(nearest.id.replacingOccurrences(of: "doe-", with: "")) {
                selectedRow = rows.first(where: { $0.stationId == stId })
                selectedStation = nearest
            }
        }

        if selectedRow == nil {
            if let targetRegionId {
                selectedRow = rows.first(where: {
                    $0.stationId == -stateId && $0.regionId == targetRegionId && $0.aqi != nil
                })
            }
            if selectedRow == nil, let targetRegionId {
                // Fallback to nearest live station inside that region if aggregate is missing.
                let regionLiveStations = stationReadings.filter { st in
                    guard st.aqi != nil,
                          let stId = Int(st.id.replacingOccurrences(of: "doe-", with: "")),
                          let r = rows.first(where: { $0.stationId == stId }) else {
                        return false
                    }
                    return r.regionId == targetRegionId
                }
                if let fallbackSt = regionLiveStations.first,
                   let stId = Int(fallbackSt.id.replacingOccurrences(of: "doe-", with: "")) {
                    selectedRow = rows.first(where: { $0.stationId == stId })
                    selectedStation = fallbackSt
                }
            }
        }

        // Only the 12h "now" index may fill the Now slot; the 24h index never stands in for it.
        guard let row = selectedRow, let nowVal = row.aqi else {
            throw ProviderError.noDataForLocation
        }

        let regionMeta = regionById[row.regionId]
        let cityEn = request.cityNameEn ?? regionMeta?.regionNameEn?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Iran"
        let cityFa = request.cityNameFa ?? regionMeta?.regionNameFa?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "ایران"

        let nowAQI = Int(nowVal.rounded())
        let todayAQI = row.aqI11.map { Int($0.rounded()) }
        let dom = dominantPollutant(from: row)
        let pollutants = buildPollutants(from: row, dominant: dom)
        let observedAt = parseDate(row.date)

        return AQIReading(
            cityNameEn: cityEn,
            cityNameFa: cityFa,
            countryCode: "IR",
            stationNameEn: selectedStation?.nameEn,
            stationNameFa: selectedStation?.nameFa,
            latitude: selectedStation?.latitude ?? request.latitude,
            longitude: selectedStation?.longitude ?? request.longitude,
            nowAQI: nowAQI,
            todayAverageAQI: todayAQI,
            dominantPollutant: dom,
            pollutants: pollutants,
            hourlyHistory: [],
            nearestStations: Array(stationReadings.prefix(8)),
            tomorrowForecast: nil,
            source: .doeAQMS,
            isOfficial: true,
            isModelEstimate: false,
            semantics: .doeAQMS,
            observedAt: observedAt,
            fetchedAt: Date()
        )
    }

    private static func inferRegionId(
        rows: [DOEAQIRowDTO],
        stations: [DOEStationDTO],
        latitude: Double,
        longitude: Double
    ) -> Int? {
        let stationById = Dictionary(stations.map { ($0.stationId, $0) }, uniquingKeysWith: { first, _ in first })
        var bestRegion: Int?
        var bestDist = Double.infinity
        for row in rows where row.stationId > 0 && (row.aqi != nil || row.aqI11 != nil) {
            guard let st = stationById[row.stationId],
                  let lat = st.latitude, let lon = st.longitude,
                  lat != 0, lon != 0 else {
                continue
            }
            let d = GeoMath.haversineKm(lat1: latitude, lon1: longitude, lat2: lat, lon2: lon)
            if d < bestDist {
                bestDist = d
                bestRegion = row.regionId
            }
        }
        return bestRegion
    }

    private static func dominantPollutant(from row: DOEAQIRowDTO) -> PollutantKind? {
        let pairs: [(PollutantKind, Double?)] = [
            (.pm25, row.pM2_5),
            (.pm10, row.pM10),
            (.co, row.co),
            (.no2, row.nO2),
            (.o3, row.o3),
            (.so2, row.sO2)
        ]
        if let aqi = row.aqi {
            if let matching = pairs.first(where: { ($0.1 ?? -1) >= aqi - 0.5 }) {
                return matching.0
            }
        }
        return pairs
            .compactMap { kind, val in val.map { (kind, $0) } }
            .max(by: { $0.1 < $1.1 })?
            .0
    }

    private static func buildPollutants(from row: DOEAQIRowDTO, dominant: PollutantKind?) -> [PollutantValue] {
        let candidates: [(PollutantKind, Double?)] = [
            (.pm25, row.pM2_5),
            (.pm10, row.pM10),
            (.o3, row.o3),
            (.no2, row.nO2),
            (.so2, row.sO2),
            (.co, row.co)
        ]
        return candidates.compactMap { kind, val in
            guard let val else { return nil }
            return PollutantValue(
                kind: kind,
                value: val,
                unit: .aqiSubIndex,
                isDominant: kind == dominant
            )
        }
    }

    /// Accepts `yyyy-MM-ddTHH:mm:ss` with optional fractional seconds and an optional zone
    /// suffix; zone-less values are Tehran local time. Returns nil when the time is unknown.
    static func parseDate(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }

        let zoned = ISO8601DateFormatter()
        zoned.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = zoned.date(from: raw) { return date }
        zoned.formatOptions = [.withInternetDateTime]
        if let date = zoned.date(from: raw) { return date }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = ParsingHelpers.tehranTimeZone
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSSS", "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss.SS",
                       "yyyy-MM-dd'T'HH:mm:ss.S", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: raw) { return date }
        }
        return nil
    }
}
