import Foundation
import Testing
@testable import HavaCore

private func fixturesDirectory() -> URL {
    var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    for _ in 0..<4 {
        let candidate = dir.appendingPathComponent("Fixtures")
        if FileManager.default.fileExists(atPath: candidate.path) {
            return candidate
        }
        dir = dir.deletingLastPathComponent()
    }
    return URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Tests/Fixtures")
}

@Test("EPA AQI band boundaries")
func bandBoundaries() {
    #expect(AQIBand.from(aqi: 0) == .good)
    #expect(AQIBand.from(aqi: 50) == .good)
    #expect(AQIBand.from(aqi: 51) == .moderate)
    #expect(AQIBand.from(aqi: 100) == .moderate)
    #expect(AQIBand.from(aqi: 101) == .unhealthyForSensitive)
    #expect(AQIBand.from(aqi: 150) == .unhealthyForSensitive)
    #expect(AQIBand.from(aqi: 151) == .unhealthy)
    #expect(AQIBand.from(aqi: 200) == .unhealthy)
    #expect(AQIBand.from(aqi: 201) == .veryUnhealthy)
    #expect(AQIBand.from(aqi: 300) == .veryUnhealthy)
    #expect(AQIBand.from(aqi: 301) == .hazardous)
    #expect(AQIBand.from(aqi: 500) == .hazardous)
}

@Test("City catalog loading and bilingual search")
func cityCatalogSearch() {
    #expect(CityCatalog.allCities.count >= 250)
    #expect(CityCatalog.allCities.first?.id == "tehran")
    #expect(CityCatalog.search("اصفهان").contains(where: { $0.nameEn == "Isfahan" }))
    #expect(CityCatalog.search("شيراز").contains(where: { $0.nameEn == "Shiraz" }))
    #expect(CityCatalog.search("paris").contains(where: { $0.countryCode == "FR" }))
}

@Test("Tehran AirNow home.html parser")
func tehranHomeParser() throws {
    let html = try String(contentsOf: fixturesDirectory().appendingPathComponent("tehran/home.html"), encoding: .utf8)
    let snap = try TehranAQCCParser.parseHomeHTML(html)
    #expect(snap.nowAQI == 98)
    #expect(snap.today24hAQI == 101)
    #expect(snap.nowDominantPollutant == .pm25)
    #expect(snap.nowBandDescFa == "قابل قبول")
    #expect(snap.todayBandDescFa == "ناسالم برای گروه‌های حساس")
    #expect(snap.jalaliDateText == "شنبه 1405/09/07")
    #expect(snap.hourly48h.count == 49)
    #expect(snap.hourly48h.last?.aqi == 98)
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = ParsingHelpers.tehranTimeZone
    let lastHour = cal.component(.hour, from: snap.hourly48h.last!.date)
    #expect(lastHour == 12)
}

@Test("Tehran OnlineAQI and GetPointList parsers")
func tehranOnlineAndStations() throws {
    let onlineHTML = try String(contentsOf: fixturesDirectory().appendingPathComponent("tehran/online_aqi.html"), encoding: .utf8)
    let details = TehranAQCCParser.parseOnlineAQIHTML(onlineHTML)
    #expect(details.count == 6)
    #expect(details.first(where: { $0.kind == .pm25 })?.current == 98)

    let ptsData = try Data(contentsOf: fixturesDirectory().appendingPathComponent("tehran/get_point_list.json"))
    let pts = try TehranAQCCParser.parsePointListJSON(ptsData)
    #expect(pts.count == 24)
}

@Test("DOE AQMS Isfahan fixture parser")
func doeIsfahanParser() throws {
    let dir = fixturesDirectory().appendingPathComponent("doe")
    let login = try DOEParser.parseLogin(Data(contentsOf: dir.appendingPathComponent("login.json")))
    #expect(login.expiresIn == 1799)

    let rows = try DOEParser.parseAQIRows(Data(contentsOf: dir.appendingPathComponent("aqi_isfahan.json")))
    let stations = try DOEParser.parseStations(Data(contentsOf: dir.appendingPathComponent("stations_isfahan.json")))
    let regions = try DOEParser.parseRegions(Data(contentsOf: dir.appendingPathComponent("regions_isfahan.json")))
    let req = CityCatalog.find(byName: "Isfahan")!.toRequest()

    let reading = try DOEParser.buildReading(rows: rows, stations: stations, regions: regions, request: req)
    #expect(reading.nowAQI == 147)
    #expect(reading.todayAverageAQI == 133)
    #expect(reading.dominantPollutant == .pm25)
    #expect(reading.isOfficial)
    #expect(!reading.isModelEstimate)
    #expect(reading.nearestStations.first?.nameEn.hasPrefix("Station ") == false)
}

@Test("Open-Meteo Paris fixture parser")
func openMeteoParisParser() throws {
    let data = try Data(contentsOf: fixturesDirectory().appendingPathComponent("openmeteo/paris.json"))
    let req = CityCatalog.find(byName: "Paris")!.toRequest()
    let reading = try OpenMeteoParser.parse(data, request: req)
    #expect(reading.nowAQI == 80)
    #expect(reading.todayAverageAQI != nil)
    #expect(reading.tomorrowForecast != nil)
    #expect(!reading.isOfficial)
    #expect(reading.isModelEstimate)
}

@Test("AQICache disk persistence")
func cachePersistence() async throws {
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("hava-swift-test-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let cache = AQICache(directoryURL: tmpDir)
    let reading = AQIReading(
        cityNameEn: "Tehran",
        cityNameFa: "تهران",
        countryCode: "IR",
        latitude: 35.7,
        longitude: 51.4,
        nowAQI: 98,
        todayAverageAQI: 101,
        source: .tehranAQCC,
        isOfficial: true,
        isModelEstimate: false,
        semantics: .tehranAQCC,
        observedAt: Date()
    )
    await cache.save(reading, for: "tehran-city")

    let reloaded = AQICache(directoryURL: tmpDir)
    let fetched = await reloaded.reading(for: "tehran-city")
    #expect(fetched?.nowAQI == 98)
    #expect(fetched?.todayAverageAQI == 101)
}

@Test("DOE duplicate station/region ids don't crash and 24h index never fills Now")
func doeDuplicatesAndMissingNow() throws {
    let dir = fixturesDirectory().appendingPathComponent("doe")
    let rows = try DOEParser.parseAQIRows(Data(contentsOf: dir.appendingPathComponent("aqi_isfahan.json")))
    let stations = try DOEParser.parseStations(Data(contentsOf: dir.appendingPathComponent("stations_isfahan.json")))
    let regions = try DOEParser.parseRegions(Data(contentsOf: dir.appendingPathComponent("regions_isfahan.json")))
    let req = CityCatalog.find(byName: "Isfahan")!.toRequest()

    let duplicated = try DOEParser.buildReading(rows: rows, stations: stations + stations, regions: regions + regions, request: req)
    #expect(duplicated.nowAQI == 147)

    let noNowRows = rows.map { row in
        DOEAQIRowDTO(id: row.id, stateId: row.stateId, regionId: row.regionId, stationId: row.stationId,
                     co: row.co, o3: row.o3, nO2: row.nO2, sO2: row.sO2, pM10: row.pM10, pM2_5: row.pM2_5,
                     aqi: nil, aqI11: row.aqI11, aqI11Last: row.aqI11Last, date: row.date)
    }
    #expect(throws: ProviderError.noDataForLocation) {
        try DOEParser.buildReading(rows: noNowRows, stations: stations, regions: regions, request: req)
    }
}

@Test("DOE date parsing accepts fractional seconds and zones, nil when unknown")
func doeDateParsing() {
    let plain = DOEParser.parseDate("2026-11-28T14:00:00")
    #expect(plain != nil)
    let fractional = DOEParser.parseDate("2026-11-28T14:00:00.123")
    #expect(fractional != nil && plain != nil && abs(fractional!.timeIntervalSince(plain!)) < 1)
    #expect(DOEParser.parseDate("2026-11-28T10:30:00Z") == plain)
    #expect(DOEParser.parseDate("") == nil)
    #expect(DOEParser.parseDate("not a date") == nil)
    #expect(DOEParser.parseDate(nil) == nil)
}

@Test("Stale cache older than the maximum age is not served")
func cacheMaximumAge() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hava-cache-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let cache = AQICache(directoryURL: dir)
    let req = CityCatalog.find(byName: "Paris")!.toRequest()
    let old = AQIReading(cityNameEn: "Paris", cityNameFa: "پاریس", countryCode: "FR", latitude: req.latitude,
                         longitude: req.longitude, nowAQI: 80, todayAverageAQI: 82, source: .openMeteo,
                         isOfficial: false, isModelEstimate: true, semantics: .openMeteo,
                         observedAt: Date().addingTimeInterval(-(AQIService.maximumCacheAge + 60)))
    await cache.save(old, for: req.cacheKey)
    let service = AQIService(cache: cache)
    #expect(await service.cachedReading(for: req) == nil)
}
