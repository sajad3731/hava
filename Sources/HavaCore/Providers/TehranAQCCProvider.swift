import Foundation

public struct TehranAQCCProvider: AQIProvider {
    public let kind: DataSourceKind = .tehranAQCC
    private let http: HTTPClient

    private static let homeURL = URL(string: "https://airnow.tehran.ir/home/home.aspx")!
    private static let onlineURL = URL(string: "https://airnow.tehran.ir/home/OnlineAQI.aspx")!
    private static let pointListURL = URL(string: "https://airnow.tehran.ir/home/OnlineAQI.aspx/GetPointList")!

    public init(http: HTTPClient = HTTPClient()) {
        self.http = http
    }

    public func fetchReading(for request: AQIRequest) async throws -> AQIReading {
        async let homeDataTask = http.get(url: Self.homeURL)
        async let onlineDataTask: Data? = try? http.get(url: Self.onlineURL)
        async let stationsFaTask: [TehranStationPoint] = (try? fetchPointList(culture: "fa-IR", gas: "")) ?? []
        async let stationsEnTask: [TehranStationPoint] = (try? fetchPointList(culture: "en-US", gas: "")) ?? []

        let homeData = try await homeDataTask
        guard let homeHTML = String(data: homeData, encoding: .utf8) else {
            throw ProviderError.parsingFailed("Tehran home HTML is not UTF-8")
        }
        let snapshot = try TehranAQCCParser.parseHomeHTML(homeHTML)

        let onlineHTML = (await onlineDataTask).flatMap { String(data: $0, encoding: .utf8) }
        let onlineDetails = onlineHTML.map { TehranAQCCParser.parseOnlineAQIHTML($0) } ?? []

        let stationsFa = await stationsFaTask
        let stationsEn = await stationsEnTask
        let stationReadings = buildStationReadings(
            faPoints: stationsFa,
            enPoints: stationsEn,
            userLat: request.latitude,
            userLon: request.longitude
        )

        var nowAQI = snapshot.nowAQI
        var officialBandFa = snapshot.nowBandDescFa
        var dominant = snapshot.nowDominantPollutant
        var selectedStationEn: String?
        var selectedStationFa: String?
        var readingLat = request.latitude
        var readingLon = request.longitude
        var semantics = IndexSemantics.tehranAQCC
        var hourlyHistory = snapshot.hourly48h
        var pollutants = buildCityPollutants(
            onlineDetails: onlineDetails,
            fallbackAverages: snapshot.todayPollutantAverages,
            dominant: dominant
        )

        if request.stationMode == .nearestStation,
           let nearest = stationReadings.first(where: { $0.aqi != nil }) {
            if let stAQI = nearest.aqi {
                nowAQI = stAQI
                officialBandFa = nil
            }
            // The hourly series is city-wide; don't plot it (or derive a trend) against a station value.
            semantics = .tehranStation
            hourlyHistory = []
            selectedStationEn = nearest.nameEn
            selectedStationFa = nearest.nameFa
            readingLat = nearest.latitude
            readingLon = nearest.longitude
            if let stDom = nearest.dominantPollutant {
                dominant = stDom
            }
            let stationPollutants = await fetchStationPollutants(
                stationNameFa: nearest.nameFa,
                dominant: dominant
            )
            if !stationPollutants.isEmpty {
                pollutants = stationPollutants
            }
        }

        let observedAt = snapshot.hourly48h.last?.date

        return AQIReading(
            cityNameEn: "Tehran",
            cityNameFa: "تهران",
            countryCode: "IR",
            stationNameEn: selectedStationEn,
            stationNameFa: selectedStationFa,
            latitude: readingLat,
            longitude: readingLon,
            nowAQI: nowAQI,
            todayAverageAQI: snapshot.today24hAQI,
            officialBandNameFa: officialBandFa,
            dominantPollutant: dominant,
            pollutants: pollutants,
            hourlyHistory: hourlyHistory,
            nearestStations: Array(stationReadings.prefix(8)),
            tomorrowForecast: nil,
            source: .tehranAQCC,
            isOfficial: true,
            isModelEstimate: false,
            semantics: semantics,
            observedAt: observedAt,
            fetchedAt: Date(),
            sourceJalaliDateText: snapshot.jalaliDateText
        )
    }

    private func fetchPointList(culture: String, gas: String) async throws -> [TehranStationPoint] {
        let payload: [String: String] = [
            "SId": "1",
            "Culture": culture,
            "Gas": gas,
            "hasDOE": "true",
            "hasAQC": "true"
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        let data = try await http.postJSON(url: Self.pointListURL, body: body)
        return try TehranAQCCParser.parsePointListJSON(data)
    }

    private func fetchStationPollutants(
        stationNameFa: String,
        dominant: PollutantKind?
    ) async -> [PollutantValue] {
        let gases: [(gasParam: String, kind: PollutantKind)] = [
            ("PM2_5", .pm25),
            ("PM10", .pm10),
            ("O3", .o3),
            ("NO2", .no2),
            ("SO2", .so2),
            ("CO", .co)
        ]

        return await withTaskGroup(of: PollutantValue?.self) { group in
            for entry in gases {
                group.addTask {
                    guard let points = try? await fetchPointList(culture: "fa-IR", gas: entry.gasParam),
                          let match = points.first(where: { $0.name == stationNameFa }),
                          let val = ParsingHelpers.firstInteger(in: match.value) else {
                        return nil
                    }
                    return PollutantValue(
                        kind: entry.kind,
                        value: Double(val),
                        unit: .aqiSubIndex,
                        isDominant: entry.kind == dominant
                    )
                }
            }
            var collected: [PollutantValue] = []
            for await item in group {
                if let item {
                    collected.append(item)
                }
            }
            return collected.sorted { $0.kind.symbolText < $1.kind.symbolText }
        }
    }

    private func buildStationReadings(
        faPoints: [TehranStationPoint],
        enPoints: [TehranStationPoint],
        userLat: Double,
        userLon: Double
    ) -> [AQIStationReading] {
        var enByCoord: [String: TehranStationPoint] = [:]
        for pt in enPoints {
            enByCoord["\(pt.lat),\(pt.lng)"] = pt
        }

        var readings: [AQIStationReading] = []
        for (idx, pt) in faPoints.enumerated() {
            guard let lat = Double(pt.lat), let lon = Double(pt.lng) else { continue }
            let enMatch = enByCoord["\(pt.lat),\(pt.lng)"]
                ?? (idx < enPoints.count ? enPoints[idx] : nil)
            let aqiVal = ParsingHelpers.firstInteger(in: pt.value)
            let dom = ParsingHelpers.parsePollutantKind(pt.pollution)
            let dist = GeoMath.haversineKm(lat1: userLat, lon1: userLon, lat2: lat, lon2: lon)
            readings.append(
                AQIStationReading(
                    id: "tehran-\(pt.lat)-\(pt.lng)",
                    nameEn: enMatch?.name ?? pt.name,
                    nameFa: pt.name,
                    latitude: lat,
                    longitude: lon,
                    aqi: aqiVal,
                    dominantPollutant: dom,
                    distanceKm: dist
                )
            )
        }
        return readings.sorted { ($0.distanceKm ?? .infinity) < ($1.distanceKm ?? .infinity) }
    }

    private func buildCityPollutants(
        onlineDetails: [TehranOnlinePollutantDetail],
        fallbackAverages: [PollutantKind: Int],
        dominant: PollutantKind?
    ) -> [PollutantValue] {
        if !onlineDetails.isEmpty {
            return onlineDetails.map { detail in
                PollutantValue(
                    kind: detail.kind,
                    value: Double(detail.current),
                    unit: .aqiSubIndex,
                    minAQI: detail.min,
                    maxAQI: detail.max,
                    isDominant: detail.kind == dominant
                )
            }
        }
        let order: [PollutantKind] = [.pm25, .pm10, .o3, .no2, .so2, .co]
        return order.compactMap { kind in
            guard let val = fallbackAverages[kind] else { return nil }
            return PollutantValue(
                kind: kind,
                value: Double(val),
                unit: .aqiSubIndex,
                isDominant: kind == dominant
            )
        }
    }
}
