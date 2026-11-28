import Foundation

public struct TehranHomeSnapshot: Sendable, Equatable {
    public let nowAQI: Int
    public let nowBandDescFa: String?
    public let nowDominantPollutant: PollutantKind?
    public let today24hAQI: Int?
    public let todayBandDescFa: String?
    public let jalaliDateText: String?
    public let hourly48h: [HourlyAQIPoint]
    public let todayPollutantAverages: [PollutantKind: Int]
}

public struct TehranOnlinePollutantDetail: Sendable, Equatable {
    public let kind: PollutantKind
    public let current: Int
    public let min: Int?
    public let max: Int?
}

public struct TehranStationPoint: Codable, Sendable, Equatable {
    public let name: String
    public let lat: String
    public let lng: String
    public let value: String
    public let hasPM: Bool?
    public let pollution: String?
    public let gas: String?

    enum CodingKeys: String, CodingKey {
        case name = "Name"
        case lat = "Lat"
        case lng = "Lng"
        case value = "Value"
        case hasPM = "HasPM"
        case pollution = "Pollution"
        case gas = "Gas"
    }
}

private struct WebMethodEnvelope: Decodable {
    let d: String
}

public enum TehranAQCCParser {
    public static func parseHomeHTML(_ html: String) throws -> TehranHomeSnapshot {
        let nowRaw = ParsingHelpers.elementText(id: "ContentPlaceHolder1_lblAqi3h", in: html)
        guard let nowAQI = ParsingHelpers.firstInteger(in: nowRaw) else {
            throw ProviderError.parsingFailed("Missing ContentPlaceHolder1_lblAqi3h on Tehran AirNow home page")
        }

        let nowDescFull = ParsingHelpers.elementText(id: "ContentPlaceHolder1_lblAqi3hDesc", in: html)
        let (nowBandFa, nowPollutant) = splitDesc(nowDescFull)

        let todayRaw = ParsingHelpers.elementText(id: "ContentPlaceHolder1_lblAqi24h", in: html)
        let today24hAQI = ParsingHelpers.firstInteger(in: todayRaw)

        let todayDescFull = ParsingHelpers.elementText(id: "ContentPlaceHolder1_lblAqi24hDesc", in: html)
        let (todayBandFa, _) = splitDesc(todayDescFull)

        let jalaliDate = ParsingHelpers.elementText(id: "lblDate", in: html)
        let hourly = parse48HourChart(in: html)
        let todayPollutants = parseComparisonPollutantChart(in: html)

        return TehranHomeSnapshot(
            nowAQI: nowAQI,
            nowBandDescFa: nowBandFa,
            nowDominantPollutant: nowPollutant,
            today24hAQI: today24hAQI,
            todayBandDescFa: todayBandFa,
            jalaliDateText: jalaliDate,
            hourly48h: hourly,
            todayPollutantAverages: todayPollutants
        )
    }

    public static func parseOnlineAQIHTML(_ html: String) -> [TehranOnlinePollutantDetail] {
        let mapping: [(idSuffix: String, kind: PollutantKind)] = [
            ("PM2_5", .pm25),
            ("PM10", .pm10),
            ("O3", .o3),
            ("NO2", .no2),
            ("SO2", .so2),
            ("CO", .co)
        ]

        var results: [TehranOnlinePollutantDetail] = []
        for entry in mapping {
            let prefix = "ContentPlaceHolder1_OnlineDetail\(entry.idSuffix)"
            guard let current = ParsingHelpers.firstInteger(
                in: ParsingHelpers.elementText(id: "\(prefix)_lblCurrent", in: html)
            ) else {
                continue
            }
            let minVal = ParsingHelpers.firstInteger(in: ParsingHelpers.elementText(id: "\(prefix)_lblMin", in: html))
            let maxVal = ParsingHelpers.firstInteger(in: ParsingHelpers.elementText(id: "\(prefix)_lblMax", in: html))
            results.append(TehranOnlinePollutantDetail(kind: entry.kind, current: current, min: minVal, max: maxVal))
        }
        return results
    }

    public static func parsePointListJSON(_ data: Data) throws -> [TehranStationPoint] {
        let envelope = try JSONDecoder().decode(WebMethodEnvelope.self, from: data)
        guard let innerData = envelope.d.data(using: .utf8) else {
            throw ProviderError.parsingFailed("Invalid UTF-8 in GetPointList payload")
        }
        return try JSONDecoder().decode([TehranStationPoint].self, from: innerData)
    }

    /// Splits strings like "قابل قبول آلاینده: PM2.5" or "ناسالم برای گروه‌های حساس آلاینده: PM2.5".
    private static func splitDesc(_ full: String?) -> (bandFa: String?, pollutant: PollutantKind?) {
        guard let full, !full.isEmpty else { return (nil, nil) }
        let parts = full.components(separatedBy: "آلاینده:")
        let band = parts.first?.trimmingCharacters(in: .whitespacesAndNewlines)
        let pollutant = parts.count > 1 ? ParsingHelpers.parsePollutantKind(parts[1]) : nil
        return (band?.isEmpty == true ? nil : band, pollutant)
    }

    /// Extracts 48-hour series from Highcharts `chartAQI_container`.
    /// Note: per `DateConv.js`, the literal timestamp string has +03:30 added by ASP.NET so that
    /// `new Date(Date.parse(str))` in Tehran (+03:30) produces UTC fields matching Tehran local time.
    private static func parse48HourChart(in html: String) -> [HourlyAQIPoint] {
        guard let chartRange = html.range(of: "renderTo:'chartAQI_container'") else { return [] }
        let tail = String(html[chartRange.lowerBound...])
        guard let endRange = tail.range(of: "});") else { return [] }
        let chartBlock = String(tail[..<endRange.upperBound])

        let pattern = #"\{\s*y:\s*(\d+)\s*,\s*color:\s*'[^']*'\s*,\s*x:\s*Date\.parse\('([^']+)'\)\s*\}"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsRange = NSRange(chartBlock.startIndex..<chartBlock.endIndex, in: chartBlock)

        let parserFormatter = DateFormatter()
        parserFormatter.locale = Locale(identifier: "en_US_POSIX")
        parserFormatter.dateFormat = "MM/dd/yyyy HH:mm:ss"
        parserFormatter.timeZone = ParsingHelpers.tehranTimeZone

        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone.gmt
        var tehranCalendar = Calendar(identifier: .gregorian)
        tehranCalendar.timeZone = ParsingHelpers.tehranTimeZone

        var points: [HourlyAQIPoint] = []
        for match in regex.matches(in: chartBlock, options: [], range: nsRange) {
            guard let yRange = Range(match.range(at: 1), in: chartBlock),
                  let xRange = Range(match.range(at: 2), in: chartBlock),
                  let yVal = Int(chartBlock[yRange]),
                  let browserDate = parserFormatter.date(from: String(chartBlock[xRange])) else {
                continue
            }
            let utcComps = utcCalendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: browserDate)
            if let realDate = tehranCalendar.date(from: utcComps) {
                points.append(HourlyAQIPoint(date: realDate, aqi: yVal))
            }
        }
        return points.sorted { $0.date < $1.date }
    }

    /// Parses the 6-pollutant bar comparison chart (`CO, O3, NO2, SO2, PM10, PM2.5`) on `home.aspx`.
    private static func parseComparisonPollutantChart(in html: String) -> [PollutantKind: Int] {
        guard let chartRange = html.range(of: "renderTo:'chart_container'") else { return [:] }
        let tail = String(html[chartRange.lowerBound...])
        guard let endRange = tail.range(of: "});") else { return [:] }
        let chartBlock = String(tail[..<endRange.upperBound])

        // Second series is "امروز" (today): 6 entries in order [CO, O3, NO2, SO2, PM10, PM2.5].
        let seriesMatches = chartBlock.components(separatedBy: "name: 'امروز'")
        guard seriesMatches.count >= 2 else { return [:] }
        let beforeToday = seriesMatches[0]
        guard let dataStart = beforeToday.range(of: "data: [", options: .backwards) else { return [:] }
        let slice = String(beforeToday[dataStart.upperBound...])
        guard let regex = try? NSRegularExpression(pattern: #"y:\s*(\d+)"#) else { return [:] }
        let nsRange = NSRange(slice.startIndex..<slice.endIndex, in: slice)
        let values = regex.matches(in: slice, range: nsRange).compactMap { match -> Int? in
            guard let r = Range(match.range(at: 1), in: slice) else { return nil }
            return Int(slice[r])
        }
        let order: [PollutantKind] = [.co, .o3, .no2, .so2, .pm10, .pm25]
        guard values.count == order.count else { return [:] }
        return Dictionary(uniqueKeysWithValues: zip(order, values))
    }
}
