import Foundation

public struct OpenMeteoResponseDTO: Decodable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public let utcOffsetSeconds: Int
    public let timezone: String
    public let current: CurrentDTO
    public let hourly: HourlyDTO

    enum CodingKeys: String, CodingKey {
        case latitude, longitude, timezone, current, hourly
        case utcOffsetSeconds = "utc_offset_seconds"
    }

    public struct CurrentDTO: Decodable, Sendable {
        public let time: String
        public let usAQI: Int?
        public let pm25: Double?
        public let pm10: Double?
        public let ozone: Double?
        public let nitrogenDioxide: Double?
        public let sulphurDioxide: Double?
        public let carbonMonoxide: Double?

        enum CodingKeys: String, CodingKey {
            case time
            case usAQI = "us_aqi"
            case pm25 = "pm2_5"
            case pm10 = "pm10"
            case ozone
            case nitrogenDioxide = "nitrogen_dioxide"
            case sulphurDioxide = "sulphur_dioxide"
            case carbonMonoxide = "carbon_monoxide"
        }
    }

    public struct HourlyDTO: Decodable, Sendable {
        public let time: [String]
        public let usAQI: [Int?]
        public let pm25: [Double?]?

        enum CodingKeys: String, CodingKey {
            case time
            case usAQI = "us_aqi"
            case pm25 = "pm2_5"
        }
    }
}

public enum OpenMeteoParser {
    public static func parse(_ data: Data, request: AQIRequest) throws -> AQIReading {
        let dto = try JSONDecoder().decode(OpenMeteoResponseDTO.self, from: data)
        guard let nowAQI = dto.current.usAQI else {
            throw ProviderError.noDataForLocation
        }

        let tz = TimeZone(secondsFromGMT: dto.utcOffsetSeconds) ?? .gmt
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        formatter.timeZone = tz

        guard let observedAt = formatter.date(from: dto.current.time) else {
            throw ProviderError.parsingFailed("Invalid Open-Meteo current.time: \(dto.current.time)")
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        let todayStart = calendar.startOfDay(for: observedAt)
        let tomorrowStart = calendar.date(byAdding: .day, value: 1, to: todayStart) ?? observedAt
        let dayAfterTomorrowStart = calendar.date(byAdding: .day, value: 2, to: todayStart) ?? observedAt

        var todayValues: [Int] = []
        var tomorrowValues: [Int] = []
        var historyPoints: [HourlyAQIPoint] = []

        let pm25Series = dto.hourly.pm25 ?? []
        for idx in dto.hourly.time.indices {
            let timeStr = dto.hourly.time[idx]
            guard let date = formatter.date(from: timeStr),
                  idx < dto.hourly.usAQI.count,
                  let aqi = dto.hourly.usAQI[idx] else {
                continue
            }
            let pm = idx < pm25Series.count ? pm25Series[idx] : nil
            if date <= observedAt {
                historyPoints.append(HourlyAQIPoint(date: date, aqi: aqi, pm25: pm))
            }
            if date >= todayStart && date <= observedAt {
                todayValues.append(aqi)
            } else if date >= tomorrowStart && date < dayAfterTomorrowStart {
                tomorrowValues.append(aqi)
            }
        }

        let todayMean: Int? = todayValues.isEmpty
            ? nil
            : Int((Double(todayValues.reduce(0, +)) / Double(todayValues.count)).rounded())

        let tomorrowForecast: TomorrowForecast? = if !tomorrowValues.isEmpty {
            TomorrowForecast(
                averageAQI: Int((Double(tomorrowValues.reduce(0, +)) / Double(tomorrowValues.count)).rounded()),
                maxAQI: tomorrowValues.max(),
                sourceNoteEn: "Open-Meteo hourly model forecast",
                sourceNoteFa: "پیش‌بینی ساعتی مدل Open-Meteo"
            )
        } else {
            nil
        }

        let rawPollutants: [(PollutantKind, Double?)] = [
            (.pm25, dto.current.pm25),
            (.pm10, dto.current.pm10),
            (.o3, dto.current.ozone),
            (.no2, dto.current.nitrogenDioxide),
            (.so2, dto.current.sulphurDioxide),
            (.co, dto.current.carbonMonoxide)
        ]

        let dominant = rawPollutants
            .compactMap { kind, val -> (PollutantKind, Double)? in
                guard let val else { return nil }
                return (kind, ParsingHelpers.approximateEPASubIndex(for: kind, microgramsPerCubicMeter: val))
            }
            .max(by: { $0.1 < $1.1 })?
            .0

        let pollutants: [PollutantValue] = rawPollutants.compactMap { kind, val in
            guard let val else { return nil }
            return PollutantValue(
                kind: kind,
                value: val,
                unit: .microgramsPerCubicMeter,
                isDominant: kind == dominant
            )
        }

        return AQIReading(
            cityNameEn: request.cityNameEn ?? String(format: "%.2f, %.2f", dto.latitude, dto.longitude),
            cityNameFa: request.cityNameFa ?? String(format: "%.2f, %.2f", dto.latitude, dto.longitude),
            countryCode: request.countryCode,
            latitude: request.latitude,
            longitude: request.longitude,
            nowAQI: nowAQI,
            todayAverageAQI: todayMean,
            dominantPollutant: dominant,
            pollutants: pollutants,
            hourlyHistory: Array(historyPoints.suffix(48)),
            nearestStations: [],
            tomorrowForecast: tomorrowForecast,
            source: .openMeteo,
            isOfficial: false,
            isModelEstimate: true,
            semantics: .openMeteo,
            observedAt: observedAt,
            fetchedAt: Date()
        )
    }
}
