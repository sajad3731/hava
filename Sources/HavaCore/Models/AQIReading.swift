import Foundation

public enum DataSourceKind: String, Codable, CaseIterable, Sendable {
    case tehranAQCC
    case doeAQMS
    case openMeteo

    public var displayNameEn: String {
        switch self {
        case .tehranAQCC: "Tehran AQCC"
        case .doeAQMS: "Iran DOE AQMS"
        case .openMeteo: "Open-Meteo (Model)"
        }
    }

    public var displayNameFa: String {
        switch self {
        case .tehranAQCC: "کنترل کیفیت هوای تهران"
        case .doeAQMS: "پایش کیفی هوا (محیط زیست)"
        case .openMeteo: "Open-Meteo (داده مدلی)"
        }
    }
}

public enum StationMode: String, Codable, CaseIterable, Sendable {
    case cityIndex
    case nearestStation
}

public enum ProviderOverride: String, Codable, CaseIterable, Sendable {
    case automatic
    case tehranAQCC
    case doeAQMS
    case openMeteo
}

public enum PollutantKind: String, Codable, CaseIterable, Sendable {
    case pm25
    case pm10
    case o3
    case no2
    case so2
    case co

    public var symbolText: String {
        switch self {
        case .pm25: "PM2.5"
        case .pm10: "PM10"
        case .o3: "O₃"
        case .no2: "NO₂"
        case .so2: "SO₂"
        case .co: "CO"
        }
    }
}

public enum PollutantUnit: String, Codable, Sendable {
    case aqiSubIndex
    case microgramsPerCubicMeter

    public var labelEn: String {
        switch self {
        case .aqiSubIndex: "AQI"
        case .microgramsPerCubicMeter: "µg/m³"
        }
    }

    public var labelFa: String {
        switch self {
        case .aqiSubIndex: "شاخص"
        case .microgramsPerCubicMeter: "µg/m³"
        }
    }
}

public struct PollutantValue: Codable, Sendable, Equatable, Identifiable {
    public var id: String { kind.rawValue }
    public let kind: PollutantKind
    public let value: Double
    public let unit: PollutantUnit
    public let minAQI: Int?
    public let maxAQI: Int?
    public let isDominant: Bool

    public init(
        kind: PollutantKind,
        value: Double,
        unit: PollutantUnit,
        minAQI: Int? = nil,
        maxAQI: Int? = nil,
        isDominant: Bool = false
    ) {
        self.kind = kind
        self.value = value
        self.unit = unit
        self.minAQI = minAQI
        self.maxAQI = maxAQI
        self.isDominant = isDominant
    }
}

public struct HourlyAQIPoint: Codable, Sendable, Equatable, Identifiable {
    public var id: Date { date }
    public let date: Date
    public let aqi: Int
    public let pm25: Double?

    public init(date: Date, aqi: Int, pm25: Double? = nil) {
        self.date = date
        self.aqi = aqi
        self.pm25 = pm25
    }
}

public struct AQIStationReading: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let nameEn: String
    public let nameFa: String
    public let latitude: Double
    public let longitude: Double
    public let aqi: Int?
    public let dominantPollutant: PollutantKind?
    public let distanceKm: Double?

    public init(
        id: String,
        nameEn: String,
        nameFa: String,
        latitude: Double,
        longitude: Double,
        aqi: Int?,
        dominantPollutant: PollutantKind? = nil,
        distanceKm: Double? = nil
    ) {
        self.id = id
        self.nameEn = nameEn
        self.nameFa = nameFa
        self.latitude = latitude
        self.longitude = longitude
        self.aqi = aqi
        self.dominantPollutant = dominantPollutant
        self.distanceKm = distanceKm
    }
}

public struct TomorrowForecast: Codable, Sendable, Equatable {
    public let averageAQI: Int
    public let maxAQI: Int?
    public let sourceNoteEn: String
    public let sourceNoteFa: String

    public init(averageAQI: Int, maxAQI: Int?, sourceNoteEn: String, sourceNoteFa: String) {
        self.averageAQI = averageAQI
        self.maxAQI = maxAQI
        self.sourceNoteEn = sourceNoteEn
        self.sourceNoteFa = sourceNoteFa
    }
}

public struct IndexSemantics: Codable, Sendable, Equatable {
    public let nowLabelEn: String
    public let nowLabelFa: String
    public let todayLabelEn: String
    public let todayLabelFa: String

    public init(nowLabelEn: String, nowLabelFa: String, todayLabelEn: String, todayLabelFa: String) {
        self.nowLabelEn = nowLabelEn
        self.nowLabelFa = nowLabelFa
        self.todayLabelEn = todayLabelEn
        self.todayLabelFa = todayLabelFa
    }

    public static let tehranAQCC = IndexSemantics(
        nowLabelEn: "Now (3-hour / nowcast index)",
        nowLabelFa: "شاخص هم‌اکنون (۳ ساعته)",
        todayLabelEn: "Today (24h index, 11:00–11:00)",
        todayLabelFa: "شاخص ۲۴ ساعته (۱۱ دیروز تا ۱۱ امروز)"
    )

    /// Tehran "nearest station" mode: Now is the station's own value, Today stays the official city index.
    public static let tehranStation = IndexSemantics(
        nowLabelEn: "Now (nearest station)",
        nowLabelFa: "هم‌اکنون (نزدیک‌ترین ایستگاه)",
        todayLabelEn: "Today (Tehran city 24h index, 11:00–11:00)",
        todayLabelFa: "شاخص ۲۴ ساعته کل شهر تهران (۱۱ تا ۱۱)"
    )

    public static let doeAQMS = IndexSemantics(
        nowLabelEn: "Now (12h weighted index)",
        nowLabelFa: "هم‌اکنون (میانگین وزنی ۱۲ ساعته)",
        todayLabelEn: "Today (24h index, 11:00–11:00)",
        todayLabelFa: "امروز (میانگین ۲۴ ساعته ۱۱ تا ۱۱)"
    )

    public static let openMeteo = IndexSemantics(
        nowLabelEn: "Now (Model data, not station)",
        nowLabelFa: "هم‌اکنون (داده مدلی، غیر ایستگاهی)",
        todayLabelEn: "Today mean (00:00–now, model)",
        todayLabelFa: "میانگین امروز (بامداد تاکنون، مدلی)"
    )
}

public struct AQIReading: Codable, Sendable, Equatable {
    public let cityNameEn: String
    public let cityNameFa: String
    public let countryCode: String
    public let stationNameEn: String?
    public let stationNameFa: String?
    public let latitude: Double
    public let longitude: Double
    public let nowAQI: Int
    public let todayAverageAQI: Int?
    public let band: AQIBand
    public let officialBandNameFa: String?
    public let dominantPollutant: PollutantKind?
    public let pollutants: [PollutantValue]
    public let hourlyHistory: [HourlyAQIPoint]
    public let nearestStations: [AQIStationReading]
    public let tomorrowForecast: TomorrowForecast?
    public let source: DataSourceKind
    public let isOfficial: Bool
    public let isModelEstimate: Bool
    public let semantics: IndexSemantics
    /// When the source measured the values; nil when the source gave no usable time.
    public let observedAt: Date?
    public let fetchedAt: Date
    public let sourceJalaliDateText: String?
    public let isStale: Bool

    public init(
        cityNameEn: String,
        cityNameFa: String,
        countryCode: String,
        stationNameEn: String? = nil,
        stationNameFa: String? = nil,
        latitude: Double,
        longitude: Double,
        nowAQI: Int,
        todayAverageAQI: Int?,
        band: AQIBand? = nil,
        officialBandNameFa: String? = nil,
        dominantPollutant: PollutantKind? = nil,
        pollutants: [PollutantValue] = [],
        hourlyHistory: [HourlyAQIPoint] = [],
        nearestStations: [AQIStationReading] = [],
        tomorrowForecast: TomorrowForecast? = nil,
        source: DataSourceKind,
        isOfficial: Bool,
        isModelEstimate: Bool,
        semantics: IndexSemantics,
        observedAt: Date?,
        fetchedAt: Date = Date(),
        sourceJalaliDateText: String? = nil,
        isStale: Bool = false
    ) {
        self.cityNameEn = cityNameEn
        self.cityNameFa = cityNameFa
        self.countryCode = countryCode
        self.stationNameEn = stationNameEn
        self.stationNameFa = stationNameFa
        self.latitude = latitude
        self.longitude = longitude
        self.nowAQI = nowAQI
        self.todayAverageAQI = todayAverageAQI
        self.band = band ?? AQIBand.from(aqi: nowAQI)
        self.officialBandNameFa = officialBandNameFa
        self.dominantPollutant = dominantPollutant
        self.pollutants = pollutants
        self.hourlyHistory = hourlyHistory
        self.nearestStations = nearestStations
        self.tomorrowForecast = tomorrowForecast
        self.source = source
        self.isOfficial = isOfficial
        self.isModelEstimate = isModelEstimate
        self.semantics = semantics
        self.observedAt = observedAt
        self.fetchedAt = fetchedAt
        self.sourceJalaliDateText = sourceJalaliDateText
        self.isStale = isStale
    }

    public func markedStale() -> AQIReading {
        AQIReading(
            cityNameEn: cityNameEn,
            cityNameFa: cityNameFa,
            countryCode: countryCode,
            stationNameEn: stationNameEn,
            stationNameFa: stationNameFa,
            latitude: latitude,
            longitude: longitude,
            nowAQI: nowAQI,
            todayAverageAQI: todayAverageAQI,
            band: band,
            officialBandNameFa: officialBandNameFa,
            dominantPollutant: dominantPollutant,
            pollutants: pollutants,
            hourlyHistory: hourlyHistory,
            nearestStations: nearestStations,
            tomorrowForecast: tomorrowForecast,
            source: source,
            isOfficial: isOfficial,
            isModelEstimate: isModelEstimate,
            semantics: semantics,
            observedAt: observedAt,
            fetchedAt: fetchedAt,
            sourceJalaliDateText: sourceJalaliDateText,
            isStale: true
        )
    }

    /// PM2.5 concentration or index proxy used to scale atmospheric haze density.
    public var pm25Indicator: Double {
        if let pm25 = pollutants.first(where: { $0.kind == .pm25 }) {
            switch pm25.unit {
            case .microgramsPerCubicMeter:
                return pm25.value
            case .aqiSubIndex:
                return pm25.value * 0.45
            }
        }
        return Double(nowAQI) * 0.45
    }

    /// Trend direction comparing the latest reading against the previous hourly point (if available).
    public var trendDelta: Int? {
        guard hourlyHistory.count >= 2 else { return nil }
        let sorted = hourlyHistory.sorted { $0.date < $1.date }
        guard let prev = sorted.dropLast().last else { return nil }
        return nowAQI - prev.aqi
    }
}
